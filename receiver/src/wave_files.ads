--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

--  Writer of WAV files with integer PCM samples (WAVE_FORMAT_EXTENSIBLE).
--
--  The header is written with the maximum RIFF and data lengths, so the file
--  is usable even if the program is killed. Close writes the actual lengths.

with Ada.Streams;
with Interfaces;

private with Ada.Streams.Stream_IO;

package Wave_Files is

   type Wave_File is tagged limited private;

   function Is_Open (Self : Wave_File) return Boolean;

   procedure Create
     (Self             : in out Wave_File;
      Name             : String;
      Channels         : Interfaces.Unsigned_16;
      Bytes_Per_Sample : Interfaces.Unsigned_16;
      Sample_Rate      : Interfaces.Unsigned_32)
     with Pre => not Self.Is_Open, Post => Self.Is_Open;
   --  Create the file and write the header

   procedure Write
     (Self : in out Wave_File;
      Data : Ada.Streams.Stream_Element_Array)
     with Pre => Self.Is_Open;
   --  Append interleaved little-endian samples

   procedure Write_Silence
     (Self   : in out Wave_File;
      Length : Ada.Streams.Stream_Element_Count)
     with Pre => Self.Is_Open;
   --  Append Length zero bytes

   procedure Close (Self : in out Wave_File)
     with Pre => Self.Is_Open, Post => not Self.Is_Open;
   --  Write the actual lengths to the header (if they fit in 32 bits) and
   --  close the file

private

   type Wave_File is tagged limited record
      File : Ada.Streams.Stream_IO.File_Type;
   end record;

   function Is_Open (Self : Wave_File) return Boolean is
     (Ada.Streams.Stream_IO.Is_Open (Self.File));

end Wave_Files;
