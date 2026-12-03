--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

package body Mic_Array.IPv4_Addresses is

   -----------
   -- Parse --
   -----------

   procedure Parse
     (Text    : String;
      Value   : out IPv4_Address;
      Success : out Boolean)
   is
      Result         : IPv4_Address := [others => 0];
      Part           : Positive := Result'First;  --  Current number index
      Number         : Natural := 0;
      Digits_In_Part : Natural := 0;
   begin
      Value := [others => 0];
      Success := False;

      for Character of Text loop
         case Character is
            when '0' .. '9' =>
               Number := Number * 10
                 + (Standard.Character'Pos (Character)
                    - Standard.Character'Pos ('0'));
               Digits_In_Part := Digits_In_Part + 1;

               if Number > 255 or Digits_In_Part > 3 then
                  return;
               end if;

            when '.' =>
               if Digits_In_Part = 0 or Part = Result'Last then
                  return;
               end if;

               Result (Part) := Interfaces.Unsigned_8 (Number);
               Part := Part + 1;
               Number := 0;
               Digits_In_Part := 0;

            when others =>
               return;
         end case;
      end loop;

      if Digits_In_Part > 0 and Part = Result'Last then
         Result (Part) := Interfaces.Unsigned_8 (Number);
         Value := Result;
         Success := True;
      end if;
   end Parse;

end Mic_Array.IPv4_Addresses;
