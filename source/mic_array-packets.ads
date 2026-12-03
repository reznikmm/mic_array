--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

--  Format of UDP packets with audio of the microphone array.
--
--  A packet is a 16-byte header followed by the samples. All numbers are
--  little-endian.
--
--  | Offset | Size | Field                                               |
--  | ------ | ---- | --------------------------------------------------- |
--  |  0     | 1    | Format version, 1                                   |
--  |  1     | 1    | Flags: bit 0 - Restarted, bit 1 - Bus_Mismatch      |
--  |  2     | 1    | Microphone count, 4                                 |
--  |  3     | 1    | Bytes per sample, 3                                 |
--  |  4     | 4    | Sequence number (unsigned)                          |
--  |  8     | 4    | Sample rate in Hz (unsigned)                        |
--  | 12     | 4    | Bus offset in nanoseconds (signed)                  |
--  | 16     | 768  | 64 frames, each frame is 4 samples (microphones     |
--  |        |      | 1 .. 4), each sample is 24-bit signed integer      |
--
--  Microphones 1 and 2 are the left and right channels of the first I2S
--  bus, microphones 3 and 4 are the left and right channels of the second
--  bus.

with Interfaces;

package Mic_Array.Packets is
   pragma Pure;

   Format_Version    : constant := 1;
   Microphone_Count  : constant := 4;
   Bytes_Per_Sample  : constant := 3;
   Frames_Per_Packet : constant := 64;
   Header_Length     : constant := 16;

   Payload_Length : constant :=
     Frames_Per_Packet * Microphone_Count * Bytes_Per_Sample;

   Packet_Length : constant := Header_Length + Payload_Length;

   type Byte_Array is array (Positive range <>) of Interfaces.Unsigned_8;

   subtype Packet is Byte_Array (1 .. Packet_Length);

   type Half_Word_Array is array (Positive range <>)
     of Interfaces.Unsigned_16;

   Half_Words_Per_Frame : constant := 4;
   --  A stereo frame of 24-bit I2S data (32-bit slots) as stored by DMA:
   --  left MSB half-word, left LSB half-word, right MSB, right LSB. The low
   --  eight bits of the LSB half-word are padding.

   subtype Bus_Frames is
     Half_Word_Array (1 .. Frames_Per_Packet * Half_Words_Per_Frame);
   --  Stereo frames of one I2S bus for one packet

   type Header is record
      Sequence     : Interfaces.Unsigned_32 := 0;
      --  The number of the packet. Each packet takes Frames_Per_Packet
      --  frames, a gap in sequence numbers means lost frames.

      Restarted    : Boolean := False;
      --  The capture was restarted before this packet, so frames are not
      --  continuous with the previous packet and Bus_Offset could change.

      Bus_Mismatch : Boolean := False;
      --  The I2S buses were not in sync when the packet was collected

      Sample_Rate  : Interfaces.Unsigned_32 := 0;
      --  The actual sample rate in Hz

      Bus_Offset   : Interfaces.Integer_32 := 0;
      --  Start of the second bus minus start of the first bus in
      --  nanoseconds
   end record;

   procedure Encode
     (Value      : Header;
      First_Bus  : Bus_Frames;
      Second_Bus : Bus_Frames;
      Result     : out Packet);
   --  Write the header and the samples of both buses into Result

   subtype Frame_Index is Positive range 1 .. Frames_Per_Packet;
   subtype Microphone_Index is Positive range 1 .. Microphone_Count;

   type Sample_Value is range -2 ** 23 .. 2 ** 23 - 1;

   use type Interfaces.Unsigned_8;

   function Is_Valid (Data : Byte_Array) return Boolean is
     (Data'Length = Packet_Length
      and then Data (Data'First) = Format_Version
      and then Data (Data'First + 2) = Microphone_Count
      and then Data (Data'First + 3) = Bytes_Per_Sample);
   --  Check the length and constant fields of the header

   function Decode_Header (Data : Packet) return Header
     with Pre => Is_Valid (Data);

   function Sample
     (Data       : Packet;
      Frame      : Frame_Index;
      Microphone : Microphone_Index) return Sample_Value
     with Pre => Is_Valid (Data);

end Mic_Array.Packets;
