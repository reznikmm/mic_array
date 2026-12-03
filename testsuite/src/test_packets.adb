--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

with Interfaces;

with Mic_Array.IPv4_Addresses;
with Mic_Array.Packets;

package body Test_Packets is

   use type Interfaces.Integer_32;
   use type Mic_Array.IPv4_Addresses.IPv4_Address;
   use type Mic_Array.Packets.Byte_Array;
   use type Mic_Array.Packets.Header;
   use type Mic_Array.Packets.Sample_Value;

   package Packets renames Mic_Array.Packets;

   Silence : constant Packets.Bus_Frames := [others => 0];

   -----------------------
   -- Test_IPv4_Address --
   -----------------------

   procedure Test_IPv4_Address (Op : in out Trendy_Test.Operation'Class) is
      Value   : Mic_Array.IPv4_Addresses.IPv4_Address;
      Success : Boolean;

      procedure Check_Invalid (Text : String);

      -------------------
      -- Check_Invalid --
      -------------------

      procedure Check_Invalid (Text : String) is
      begin
         Mic_Array.IPv4_Addresses.Parse (Text, Value, Success);
         Op.Assert (not Success);
         Op.Assert (Value = [0, 0, 0, 0]);
      end Check_Invalid;

   begin
      Op.Register (Parallelize => False);

      Mic_Array.IPv4_Addresses.Parse ("192.168.1.10", Value, Success);
      Op.Assert (Success);
      Op.Assert (Value = [192, 168, 1, 10]);

      Mic_Array.IPv4_Addresses.Parse ("0.0.0.255", Value, Success);
      Op.Assert (Success);
      Op.Assert (Value = [0, 0, 0, 255]);

      Check_Invalid ("");
      Check_Invalid ("192.168.1");
      Check_Invalid ("192.168.1.10.5");
      Check_Invalid ("192.168.1.256");
      Check_Invalid ("192.168..10");
      Check_Invalid ("192.168.1.");
      Check_Invalid (" 192.168.1.10");
      Check_Invalid ("1.2.3.0004");
   end Test_IPv4_Address;

   -----------------
   -- Test_Header --
   -----------------

   procedure Test_Header (Op : in out Trendy_Test.Operation'Class) is
      Value  : constant Packets.Header :=
        (Sequence     => 16#0102_0304#,
         Restarted    => True,
         Bus_Mismatch => False,
         Sample_Rate  => 16_000,
         Bus_Offset   => -70);
      Result : Packets.Packet;
   begin
      Op.Register (Parallelize => False);

      Packets.Encode (Value, Silence, Silence, Result);

      Op.Assert (Packets.Is_Valid (Result));
      Op.Assert
        (Result (1 .. Packets.Header_Length) =
           [1, 1, 4, 3,
            16#04#, 16#03#, 16#02#, 16#01#,
            16#80#, 16#3E#, 0, 0,
            16#BA#, 16#FF#, 16#FF#, 16#FF#]);
      Op.Assert (Packets.Decode_Header (Result) = Value);
   end Test_Header;

   ------------------
   -- Test_Samples --
   ------------------

   procedure Test_Samples (Op : in out Trendy_Test.Operation'Class) is
      First_Bus  : Packets.Bus_Frames := [others => 0];
      Second_Bus : Packets.Bus_Frames := [others => 0];
      Result     : Packets.Packet;
      Last       : constant := Packets.Frames_Per_Packet;
      Last_Frame : constant Positive :=
        (Last - 1) * Packets.Half_Words_Per_Frame + 1;
   begin
      Op.Register (Parallelize => False);

      --  Frame 1: left = 1, right = -1 on the first bus
      First_Bus (1 .. 4) := [16#0000#, 16#0100#, 16#FFFF#, 16#FF00#];
      --  Frame 1: maximum and minimum values on the second bus. Padding
      --  bits are set to check they are ignored.
      Second_Bus (1 .. 4) := [16#7FFF#, 16#FFFF#, 16#8000#, 16#00FF#];
      --  Last frame: 16#123456# on microphone 4
      Second_Bus (Last_Frame + 2 .. Last_Frame + 3) := [16#1234#, 16#5600#];

      Packets.Encode ((others => <>), First_Bus, Second_Bus, Result);

      Op.Assert (Packets.Sample (Result, 1, 1) = 1);
      Op.Assert (Packets.Sample (Result, 1, 2) = -1);
      Op.Assert (Packets.Sample (Result, 1, 3) = Packets.Sample_Value'Last);
      Op.Assert (Packets.Sample (Result, 1, 4) = Packets.Sample_Value'First);
      Op.Assert (Packets.Sample (Result, Last, 4) = 16#12_3456#);
      Op.Assert (Packets.Sample (Result, Last, 3) = 0);

      Op.Assert
        (Result (Packets.Header_Length + 1 .. Packets.Header_Length + 3) =
           [1, 0, 0]);
      Op.Assert
        (Result (Result'Last - 2 .. Result'Last) = [16#56#, 16#34#, 16#12#]);
   end Test_Samples;

end Test_Packets;
