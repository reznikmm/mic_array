--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

--  Capture of four microphones on two I2S buses and streaming to Network.
--
--  * I2S4: CK - PB13, WS - PB12, SD - PA1, microphones 1 (left), 2 (right)
--  * I2S5: CK - PB0,  WS - PB1,  SD - PA10, microphones 3 (left), 4 (right)
--
--  Both buses capture 24-bit samples (Data_24, Philips) at Sample_Rate
--  continuously by circular DMA. A task packs each half of the DMA buffers
--  (Mic_Array.Packets.Frames_Per_Packet frames) into a packet and sends it.

with Interfaces;

package Audio is

   Sample_Rate : constant := 16_000;

   procedure Initialize (Success : out Boolean);
   --  Configure both I2S buses. Report errors to Console.

   procedure Start;
   --  Start capture and streaming. Call once after Initialize.

   type Statistics is record
      Packets  : Interfaces.Unsigned_32;
      --  Packets passed to Network.Send

      Lost     : Interfaces.Unsigned_32;
      --  Packets skipped because the task was late

      Restarts : Interfaces.Unsigned_32;
      --  Capture restarts after I2S/DMA errors
   end record;

   function Get_Statistics return Statistics;

end Audio;
