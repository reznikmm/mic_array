--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

package body Wave_Files is

   use type Ada.Streams.Stream_Element_Offset;
   use type Ada.Streams.Stream_IO.Count;
   use type Interfaces.Unsigned_16;
   use type Interfaces.Unsigned_32;

   Header_Length : constant := 68;
   --  RIFF header (12), "fmt " chunk (8 + 40), "data" chunk header (8)

   RIFF_Length_Index : constant := 5;
   Data_Length_Index : constant := 65;
   --  Positions (counting from 1) of the length fields in the header

   Unknown_Length : constant Interfaces.Unsigned_32 := 16#FFFF_FFFF#;

   procedure Write_Text (Self : in out Wave_File; Text : String);

   procedure Write_Unsigned_16
     (Self  : in out Wave_File;
      Value : Interfaces.Unsigned_16);

   procedure Write_Unsigned_32
     (Self  : in out Wave_File;
      Value : Interfaces.Unsigned_32);
   --  Write numbers in little-endian byte order

   -----------
   -- Close --
   -----------

   procedure Close (Self : in out Wave_File) is
      Size : constant Ada.Streams.Stream_IO.Count :=
        Ada.Streams.Stream_IO.Size (Self.File);
   begin
      if Size - 8 <= Ada.Streams.Stream_IO.Count (Unknown_Length) then
         Ada.Streams.Stream_IO.Set_Index (Self.File, RIFF_Length_Index);
         Self.Write_Unsigned_32 (Interfaces.Unsigned_32 (Size - 8));
         Ada.Streams.Stream_IO.Set_Index (Self.File, Data_Length_Index);
         Self.Write_Unsigned_32
           (Interfaces.Unsigned_32 (Size - Header_Length));
      end if;

      Ada.Streams.Stream_IO.Close (Self.File);
   end Close;

   ------------
   -- Create --
   ------------

   procedure Create
     (Self             : in out Wave_File;
      Name             : String;
      Channels         : Interfaces.Unsigned_16;
      Bytes_Per_Sample : Interfaces.Unsigned_16;
      Sample_Rate      : Interfaces.Unsigned_32)
   is
      Block_Align : constant Interfaces.Unsigned_16 :=
        Channels * Bytes_Per_Sample;

      PCM_Subformat : constant Ada.Streams.Stream_Element_Array :=
        [16#01#, 16#00#, 16#00#, 16#00#, 16#00#, 16#00#, 16#10#, 16#00#,
         16#80#, 16#00#, 16#00#, 16#AA#, 16#00#, 16#38#, 16#9B#, 16#71#];
      --  KSDATAFORMAT_SUBTYPE_PCM GUID
   begin
      Ada.Streams.Stream_IO.Create
        (Self.File, Ada.Streams.Stream_IO.Out_File, Name);

      Self.Write_Text ("RIFF");
      Self.Write_Unsigned_32 (Unknown_Length);
      Self.Write_Text ("WAVE");

      Self.Write_Text ("fmt ");
      Self.Write_Unsigned_32 (40);
      Self.Write_Unsigned_16 (16#FFFE#);  --  WAVE_FORMAT_EXTENSIBLE
      Self.Write_Unsigned_16 (Channels);
      Self.Write_Unsigned_32 (Sample_Rate);
      Self.Write_Unsigned_32
        (Sample_Rate * Interfaces.Unsigned_32 (Block_Align));
      Self.Write_Unsigned_16 (Block_Align);
      Self.Write_Unsigned_16 (8 * Bytes_Per_Sample);  --  Bits per sample
      Self.Write_Unsigned_16 (22);  --  Extension size
      Self.Write_Unsigned_16 (8 * Bytes_Per_Sample);  --  Valid bits
      Self.Write_Unsigned_32 (0);  --  Channel mask: no speaker positions
      Self.Write (PCM_Subformat);

      Self.Write_Text ("data");
      Self.Write_Unsigned_32 (Unknown_Length);
   end Create;

   -----------
   -- Write --
   -----------

   procedure Write
     (Self : in out Wave_File;
      Data : Ada.Streams.Stream_Element_Array) is
   begin
      Ada.Streams.Stream_IO.Write (Self.File, Data);
   end Write;

   -------------------
   -- Write_Silence --
   -------------------

   procedure Write_Silence
     (Self   : in out Wave_File;
      Length : Ada.Streams.Stream_Element_Count)
   is
      Zero : constant Ada.Streams.Stream_Element_Array (1 .. Length) :=
        [others => 0];
   begin
      Self.Write (Zero);
   end Write_Silence;

   ----------------
   -- Write_Text --
   ----------------

   procedure Write_Text (Self : in out Wave_File; Text : String) is
   begin
      for Char of Text loop
         Self.Write ([Character'Pos (Char)]);
      end loop;
   end Write_Text;

   -----------------------
   -- Write_Unsigned_16 --
   -----------------------

   procedure Write_Unsigned_16
     (Self  : in out Wave_File;
      Value : Interfaces.Unsigned_16) is
   begin
      Self.Write
        ([Ada.Streams.Stream_Element (Value and 16#FF#),
          Ada.Streams.Stream_Element (Interfaces.Shift_Right (Value, 8))]);
   end Write_Unsigned_16;

   -----------------------
   -- Write_Unsigned_32 --
   -----------------------

   procedure Write_Unsigned_32
     (Self  : in out Wave_File;
      Value : Interfaces.Unsigned_32) is
   begin
      for Index in 0 .. 3 loop
         Self.Write
           ([Ada.Streams.Stream_Element
               (Interfaces.Shift_Right (Value, 8 * Index) and 16#FF#)]);
      end loop;
   end Write_Unsigned_32;

end Wave_Files;
