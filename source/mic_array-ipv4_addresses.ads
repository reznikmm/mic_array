--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

--  IPv4 address in dotted-decimal text form

with Interfaces;

package Mic_Array.IPv4_Addresses is
   pragma Pure;

   type IPv4_Address is array (1 .. 4) of Interfaces.Unsigned_8;

   procedure Parse
     (Text    : String;
      Value   : out IPv4_Address;
      Success : out Boolean);
   --  Parse Text like "192.168.1.10": four decimal numbers 0 .. 255
   --  separated by dots, without spaces. Value is (others => 0) when
   --  Success is False.

end Mic_Array.IPv4_Addresses;
