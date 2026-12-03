--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

--  Microphone array on EMW3165: join WiFi, get an address by DHCP, then
--  stream audio of four microphones by UDP to Stream_Target.

with Ada.Real_Time;

with Audio;
with Console;
with Network;

procedure Mic_Array_EMW3165 is
   use type Ada.Real_Time.Time;

   Success   : Boolean;
   Streaming : Boolean := False;
   Seconds   : Natural := 0;
   Next      : Ada.Real_Time.Time := Ada.Real_Time.Clock;
begin
   Console.Initialize;
   Console.Put_Line ("EMW3165 microphone array");

   Audio.Initialize (Success);

   if Success then
      Network.Initialize (Success);
   end if;

   if not Success then
      Console.Put_Line ("Initialization failed");
      return;
   end if;

   loop
      Network.Process;

      if not Streaming and then Network.Is_Bound then
         Audio.Start;
         Streaming := True;
      end if;

      Seconds := Seconds + 1;

      if Streaming and Seconds mod 10 = 0 then
         declare
            Value : constant Audio.Statistics := Audio.Get_Statistics;
         begin
            Console.Put_Line
              ("Packets" & Value.Packets'Image
               & ", lost" & Value.Lost'Image
               & ", dropped" & Network.Dropped_Packets'Image
               & ", restarts" & Value.Restarts'Image);
         end;
      end if;

      Next := Next + Ada.Real_Time.Seconds (1);
      delay until Next;
   end loop;
end Mic_Array_EMW3165;
