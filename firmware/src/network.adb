--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

with Ada.Real_Time;
with System;

with Enet_BCM43362.Generic_Interface;
with Net.Buffers;
with Net.DHCP;
with Net.Generic_Receiver;
with Net.Headers;
with Net.Interfaces;
with Net.Protos.Arp;
with Net.Sockets.Udp;
with Net.Utils;
with SDPCM.Generic_Mapped_Resources;

with Mic_Array.IPv4_Addresses;

with Console;
with Stream_Target;
with WiFi_Credentials;

package body Network is

   use type Interfaces.Unsigned_32;
   use type Net.DHCP.State_Type;
   use type Net.Error_Code;

   --  Firmware read API implementation
   -------------------------------------

   package Firmware is new SDPCM.Generic_Mapped_Resources
     (Address         => System'To_Address (16#0804_0000#),
      Firmware_Length => 210432,
      NVRAM_Length    => 1024,
      CLM_Blob_Length => 0);
   --  See README.md how to flash firmware and NVRAM

   --  Network interface implementation
   ------------------------------------

   package WiFi_Network is new SDPCM.Generic_Network
     (WiFi_Credentials.SSID,
      WiFi_Credentials.Password,
      Security => SDPCM.WPA2_AES);

   package WiFi_Interfaces is new Enet_BCM43362.Generic_Interface
     (Resources => Firmware.Resources,
      Network   => WiFi_Network);

   MAC : aliased WiFi_Interfaces.Ifnet (Priority => System.Priority'Last);
   --  The ceiling of the send queue allows Send from a high priority task

   DHCP : Net.DHCP.Client;

   Buffer_Memory : array (1 .. 32 * 1024) of Net.Uint8
     with Alignment => 4;

   package LAN_Receiver is new Net.Generic_Receiver
     (Net.Interfaces.Ifnet_Type'Class (MAC));

   type Audio_Socket is new Net.Sockets.Udp.Socket with null record;

   overriding procedure Receive
     (Endpoint : in out Audio_Socket;
      From     : Net.Sockets.Sockaddr_In;
      Packet   : in out Net.Buffers.Buffer_Type) is null;
   --  Ignore incoming packets. The receiver task reuses the buffer.

   Socket : aliased Audio_Socket;

   Destination : Net.Sockets.Sockaddr_In;

   Dropped : Interfaces.Unsigned_32 := 0 with Atomic;

   ---------------------
   -- Dropped_Packets --
   ---------------------

   function Dropped_Packets return Interfaces.Unsigned_32 is (Dropped);

   ----------------
   -- Initialize --
   ----------------

   procedure Initialize (Success : out Boolean) is
      use type Ada.Real_Time.Time;

      type Interface_Status is (Starting, Joining, Failed, Joined);

      function Status return Interface_Status is
        (if MAC.Is_Starting then Starting
         elsif MAC.Is_Joined then Joined
         elsif MAC.Is_Failed then Failed
         else Joining);

      Next     : Ada.Real_Time.Time := Ada.Real_Time.Clock;
      Previous : Interface_Status := Starting;
      Host     : Mic_Array.IPv4_Addresses.IPv4_Address;
   begin
      Mic_Array.IPv4_Addresses.Parse (Stream_Target.Host, Host, Success);

      if not Success then
         Console.Put_Line ("Bad MIC_ARRAY_HOST: " & Stream_Target.Host);
         return;
      end if;

      Destination :=
        (Port => Net.Headers.To_Network (Net.Uint16 (Stream_Target.Port)),
         Addr => Net.Ip_Addr (Host));

      MAC.Create (Success);

      if Success then
         Console.Put_Line ("BCM43362 found, loading firmware");
      else
         Console.Put_Line ("BCM43362 not found");
         return;
      end if;

      Net.Buffers.Add_Region
        (Addr => Buffer_Memory'Address,
         Size => Buffer_Memory'Length);

      LAN_Receiver.Start;

      while Previous /= Joined loop
         Next := Next + Ada.Real_Time.Milliseconds (100);
         delay until Next;

         if Status /= Previous then
            Previous := Status;
            Console.Put_Line (Previous'Image);
         end if;
      end loop;

      Console.Put_Line
        ("Joined network! MAC " & Net.Utils.To_String (MAC.Mac));

      DHCP.Initialize (MAC'Access);

      Socket.Bind
        (Ifnet => MAC'Access,
         Addr  => (Port => Destination.Port, Addr => [0, 0, 0, 0]));
   end Initialize;

   --------------
   -- Is_Bound --
   --------------

   function Is_Bound return Boolean is
     (DHCP.Get_State = Net.DHCP.STATE_BOUND);

   -------------
   -- Process --
   -------------

   procedure Process is
      Ignore : Ada.Real_Time.Time;
      Before : constant Net.DHCP.State_Type := DHCP.Get_State;
   begin
      Net.Protos.Arp.Timeout (MAC);
      DHCP.Process (Ignore);

      if DHCP.Get_State /= Before then
         Console.Put_Line (DHCP.Get_State'Image);

         if Is_Bound then
            Console.Put_Line
              ("IP " & Net.Utils.To_String (DHCP.Get_Config.Ip)
               & ", sending to " & Stream_Target.Host
               & ":" & Stream_Target.Port'Image);
         end if;
      end if;
   end Process;

   ----------
   -- Send --
   ----------

   procedure Send (Data : Mic_Array.Packets.Packet) is
      Packet : Net.Buffers.Buffer_Type;
      Status : Net.Error_Code;
   begin
      Net.Buffers.Allocate (Packet);

      if Packet.Is_Null then
         Dropped := Dropped + 1;
         return;
      end if;

      Packet.Set_Type (Net.Buffers.UDP_PACKET);

      for Byte of Data loop
         Packet.Put_Uint8 (Byte);
      end loop;

      Socket.Send (To => Destination, Packet => Packet, Status => Status);
      --  Send takes the packet: it is sent, queued for ARP or released

      if Status = Net.ENETUNREACH then
         Dropped := Dropped + 1;
      end if;
   end Send;

end Network;
