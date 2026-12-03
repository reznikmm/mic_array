--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

with Ada.Unchecked_Conversion;

package body Mic_Array.Packets is

   use type Interfaces.Integer_32;
   use type Interfaces.Unsigned_16;
   use type Interfaces.Unsigned_32;

   Restarted_Bit    : constant Interfaces.Unsigned_8 := 1;
   Bus_Mismatch_Bit : constant Interfaces.Unsigned_8 := 2;

   function Byte
     (Value : Interfaces.Unsigned_32;
      Index : Natural) return Interfaces.Unsigned_8 is
       (Interfaces.Unsigned_8
          (Interfaces.Shift_Right (Value, 8 * Index) and 16#FF#));
   --  Index-th byte of the Value, counting from the least significant one

   function To_Unsigned_32 is new Ada.Unchecked_Conversion
     (Interfaces.Integer_32, Interfaces.Unsigned_32);

   function To_Integer_32 is new Ada.Unchecked_Conversion
     (Interfaces.Unsigned_32, Interfaces.Integer_32);

   function Read_Unsigned_32
     (Data  : Packet;
      First : Positive) return Interfaces.Unsigned_32 is
       (Interfaces.Unsigned_32 (Data (First))
        or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Data (First + 1)), 8)
        or Interfaces.Shift_Left
             (Interfaces.Unsigned_32 (Data (First + 2)), 16)
        or Interfaces.Shift_Left
             (Interfaces.Unsigned_32 (Data (First + 3)), 24));

   procedure Write_Unsigned_32
     (Data  : in out Packet;
      First : Positive;
      Value : Interfaces.Unsigned_32);

   -------------------
   -- Decode_Header --
   -------------------

   function Decode_Header (Data : Packet) return Header is
      Flags : constant Interfaces.Unsigned_8 := Data (2);
   begin
      return
        (Sequence     => Read_Unsigned_32 (Data, 5),
         Restarted    => (Flags and Restarted_Bit) /= 0,
         Bus_Mismatch => (Flags and Bus_Mismatch_Bit) /= 0,
         Sample_Rate  => Read_Unsigned_32 (Data, 9),
         Bus_Offset   => To_Integer_32 (Read_Unsigned_32 (Data, 13)));
   end Decode_Header;

   ------------
   -- Encode --
   ------------

   procedure Encode
     (Value      : Header;
      First_Bus  : Bus_Frames;
      Second_Bus : Bus_Frames;
      Result     : out Packet)
   is
      procedure Write_Channel
        (Most_Significant  : Interfaces.Unsigned_16;
         Least_Significant : Interfaces.Unsigned_16;
         Position          : in out Positive);
      --  Write a 24-bit sample as three bytes, least significant first

      -------------------
      -- Write_Channel --
      -------------------

      procedure Write_Channel
        (Most_Significant  : Interfaces.Unsigned_16;
         Least_Significant : Interfaces.Unsigned_16;
         Position          : in out Positive) is
      begin
         Result (Position) := Interfaces.Unsigned_8
           (Interfaces.Shift_Right (Least_Significant, 8));
         Result (Position + 1) := Interfaces.Unsigned_8
           (Most_Significant and 16#FF#);
         Result (Position + 2) := Interfaces.Unsigned_8
           (Interfaces.Shift_Right (Most_Significant, 8));
         Position := Position + Bytes_Per_Sample;
      end Write_Channel;

      Position : Positive := Header_Length + 1;
      Next     : Positive := 1;
      --  Index of the next stereo frame in First_Bus and Second_Bus
   begin
      Result (1) := Format_Version;
      Result (2) :=
        (if Value.Restarted then Restarted_Bit else 0)
        or (if Value.Bus_Mismatch then Bus_Mismatch_Bit else 0);
      Result (3) := Microphone_Count;
      Result (4) := Bytes_Per_Sample;
      Write_Unsigned_32 (Result, 5, Value.Sequence);
      Write_Unsigned_32 (Result, 9, Value.Sample_Rate);
      Write_Unsigned_32 (Result, 13, To_Unsigned_32 (Value.Bus_Offset));

      for Frame in Frame_Index loop
         Write_Channel (First_Bus (Next), First_Bus (Next + 1), Position);
         Write_Channel (First_Bus (Next + 2), First_Bus (Next + 3), Position);
         Write_Channel (Second_Bus (Next), Second_Bus (Next + 1), Position);
         Write_Channel
           (Second_Bus (Next + 2), Second_Bus (Next + 3), Position);
         Next := Next + Half_Words_Per_Frame;
      end loop;
   end Encode;

   ------------
   -- Sample --
   ------------

   function Sample
     (Data       : Packet;
      Frame      : Frame_Index;
      Microphone : Microphone_Index) return Sample_Value
   is
      First : constant Positive :=
        Header_Length + 1
        + ((Frame - 1) * Microphone_Count + Microphone - 1)
          * Bytes_Per_Sample;

      Raw : constant Interfaces.Unsigned_32 :=
        Interfaces.Unsigned_32 (Data (First))
        or Interfaces.Shift_Left (Interfaces.Unsigned_32 (Data (First + 1)), 8)
        or Interfaces.Shift_Left
             (Interfaces.Unsigned_32 (Data (First + 2)), 16);
   begin
      return
        (if Raw < 2 ** 23 then Sample_Value (Raw)
         else Sample_Value (Interfaces.Integer_32 (Raw) - 2 ** 24));
   end Sample;

   -----------------------
   -- Write_Unsigned_32 --
   -----------------------

   procedure Write_Unsigned_32
     (Data  : in out Packet;
      First : Positive;
      Value : Interfaces.Unsigned_32) is
   begin
      for Index in 0 .. 3 loop
         Data (First + Index) := Byte (Value, Index);
      end loop;
   end Write_Unsigned_32;

end Mic_Array.Packets;
