--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

--  WiFi (BCM43362 of EMW3165), IP stack and the UDP socket for audio

with Interfaces;

with Mic_Array.Packets;

package Network is

   procedure Initialize (Success : out Boolean);
   --  Create the network interface, start the receiver task, wait for
   --  joining the WiFi network, start DHCP and bind the audio socket.
   --  Report progress to Console.

   procedure Process;
   --  Run ARP and DHCP timers. Call it about once a second.

   function Is_Bound return Boolean;
   --  DHCP has got an IP address

   procedure Send (Data : Mic_Array.Packets.Packet);
   --  Send Data to Stream_Target.Host/Port. Call from one task only.

   function Dropped_Packets return Interfaces.Unsigned_32;
   --  Packets not sent because of lack of buffers or unreachable target

end Network;
