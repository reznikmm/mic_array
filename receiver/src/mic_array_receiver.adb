--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

--  Receive UDP packets of the microphone array and write the audio to a WAV
--  file with one channel per microphone. Usage:
--
--     mic_array_receiver <port> <output.wav>
--
--  Press Ctrl-C to stop. Lost packets are replaced with silence (up to
--  Max_Silence_Packets in a row), late and duplicate packets are dropped.

with Ada.Command_Line;
with Ada.Streams;
with Ada.Text_IO;
with Ada.Unchecked_Conversion;

with GNAT.Sockets;
with Interfaces;

with Mic_Array.Packets;

with Stop_Requests;
with Wave_Files;

procedure Mic_Array_Receiver is
   package Packets renames Mic_Array.Packets;

   use type Ada.Streams.Stream_Element_Offset;
   use type GNAT.Sockets.Error_Type;
   use type Interfaces.Integer_32;
   use type Interfaces.Unsigned_32;

   Max_Silence_Packets : constant := 250;
   --  The longest gap (1 s at 16 kHz) to fill with silence

   Poll_Timeout : constant Duration := 0.2;
   --  How often to check Ctrl-C

   subtype Packet_Buffer is
     Ada.Streams.Stream_Element_Array (1 .. Packets.Packet_Length);

   function To_Packet is new Ada.Unchecked_Conversion
     (Packet_Buffer, Packets.Packet);

   procedure Print (Text : String);
   --  Print a message to Standard_Error

   procedure Process
     (Data : Packet_Buffer;
      From : GNAT.Sockets.Sock_Addr_Type);
   --  Check the sequence of the packet and write its frames to Output

   Output : Wave_Files.Wave_File;

   Expected    : Interfaces.Unsigned_32 := 0;
   --  The sequence number of the next packet
   Sample_Rate : Interfaces.Unsigned_32 := 0;
   Bus_Offset  : Interfaces.Integer_32 := 0;

   Received   : Interfaces.Unsigned_32 := 0;
   Lost       : Interfaces.Unsigned_32 := 0;
   Late       : Interfaces.Unsigned_32 := 0;
   Invalid    : Interfaces.Unsigned_32 := 0;
   Restarts   : Interfaces.Unsigned_32 := 0;
   Mismatches : Interfaces.Unsigned_32 := 0;

   -----------
   -- Print --
   -----------

   procedure Print (Text : String) is
   begin
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, Text);
   end Print;

   -------------
   -- Process --
   -------------

   procedure Process
     (Data : Packet_Buffer;
      From : GNAT.Sockets.Sock_Addr_Type)
   is
      Value  : constant Packets.Packet := To_Packet (Data);
      Header : Packets.Header;
      Gap    : Interfaces.Unsigned_32;
   begin
      if not Packets.Is_Valid (Value) then
         Invalid := Invalid + 1;
         return;
      end if;

      Header := Packets.Decode_Header (Value);
      Gap := Header.Sequence - Expected;

      if not Output.Is_Open then
         Sample_Rate := Header.Sample_Rate;
         Bus_Offset := Header.Bus_Offset;

         Output.Create
           (Name             => Ada.Command_Line.Argument (2),
            Channels         => Packets.Microphone_Count,
            Bytes_Per_Sample => Packets.Bytes_Per_Sample,
            Sample_Rate      => Sample_Rate);

         Print
           ("Recording " & Ada.Command_Line.Argument (2) & " from "
            & GNAT.Sockets.Image (From) & ", sample rate"
            & Sample_Rate'Image & " Hz, bus offset"
            & Bus_Offset'Image & " ns");

      elsif Header.Restarted then
         Restarts := Restarts + 1;
         Print ("Capture restarted at packet" & Header.Sequence'Image);

      elsif Gap >= 2 ** 31 then
         --  The sequence number is behind Expected
         Late := Late + 1;
         return;

      elsif Gap > 0 then
         Lost := Lost + Gap;

         if Gap <= Max_Silence_Packets then
            for Index in 1 .. Gap loop
               Output.Write_Silence (Packets.Payload_Length);
            end loop;
         else
            Print
              ("Lost" & Gap'Image & " packets before packet"
               & Header.Sequence'Image & ", gap is not filled");
         end if;
      end if;

      if Header.Sample_Rate /= Sample_Rate then
         Print
           ("Sample rate changed to" & Header.Sample_Rate'Image
            & " Hz, file keeps" & Sample_Rate'Image & " Hz");
         Sample_Rate := Header.Sample_Rate;
      end if;

      if Header.Bus_Offset /= Bus_Offset then
         Bus_Offset := Header.Bus_Offset;
         Print ("Bus offset changed to" & Bus_Offset'Image & " ns");
      end if;

      if Header.Bus_Mismatch then
         Mismatches := Mismatches + 1;
      end if;

      --  The payload is interleaved 24-bit little-endian samples of
      --  microphones 1 .. 4, exactly as WAV stores them.
      Output.Write (Data (Packets.Header_Length + 1 .. Data'Last));

      Received := Received + 1;
      Expected := Header.Sequence + 1;
   end Process;

   Socket  : GNAT.Sockets.Socket_Type;
   Address : GNAT.Sockets.Sock_Addr_Type;
   Buffer  : Ada.Streams.Stream_Element_Array (1 .. Packets.Packet_Length + 1);
   --  One extra element to detect oversized datagrams
   Last    : Ada.Streams.Stream_Element_Offset;
   From    : GNAT.Sockets.Sock_Addr_Type;
begin
   if Ada.Command_Line.Argument_Count /= 2 then
      Print ("Usage: mic_array_receiver <port> <output.wav>");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   begin
      Address :=
        (Family => GNAT.Sockets.Family_Inet,
         Addr   => GNAT.Sockets.Any_Inet_Addr,
         Port   => GNAT.Sockets.Port_Type'Value
                     (Ada.Command_Line.Argument (1)));
   exception
      when Constraint_Error =>
         Print ("Wrong port number: " & Ada.Command_Line.Argument (1));
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         return;
   end;

   GNAT.Sockets.Create_Socket
     (Socket, GNAT.Sockets.Family_Inet, GNAT.Sockets.Socket_Datagram);
   GNAT.Sockets.Set_Socket_Option
     (Socket,
      GNAT.Sockets.Socket_Level,
      (GNAT.Sockets.Reuse_Address, True));
   GNAT.Sockets.Set_Socket_Option
     (Socket,
      GNAT.Sockets.Socket_Level,
      (GNAT.Sockets.Receive_Timeout, Poll_Timeout));
   GNAT.Sockets.Bind_Socket (Socket, Address);

   Print
     ("Waiting for packets on " & GNAT.Sockets.Image (Address)
      & ", press Ctrl-C to stop");

   while not Stop_Requests.Handler.Is_Requested loop
      begin
         GNAT.Sockets.Receive_Socket (Socket, Buffer, Last, From);

         if Last = Packets.Packet_Length then
            Process (Buffer (1 .. Packets.Packet_Length), From);
         else
            Invalid := Invalid + 1;
         end if;
      exception
         when Error : GNAT.Sockets.Socket_Error =>
            --  Poll_Timeout expired: go to check Ctrl-C
            if GNAT.Sockets.Resolve_Exception (Error)
              /= GNAT.Sockets.Resource_Temporarily_Unavailable
            then
               raise;
            end if;
      end;
   end loop;

   GNAT.Sockets.Close_Socket (Socket);

   if Output.Is_Open then
      Output.Close;
   end if;

   Print
     ("Packets: received" & Received'Image
      & ", lost" & Lost'Image
      & ", late" & Late'Image
      & ", invalid" & Invalid'Image
      & ", restarts" & Restarts'Image
      & ", bus mismatches" & Mismatches'Image);
end Mic_Array_Receiver;
