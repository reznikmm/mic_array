--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

with Ada.Synchronous_Task_Control;
with System;

with A0B.Callbacks.Generic_Subprogram;
with Cortex_M.DWT;
with Cortex_M_SVD.DWT;
with HAL;
with STM32.I2S.DMA_I2S_4;
with STM32.I2S.DMA_I2S_5;

with Mic_Array.Packets;

with Console;
with Network;

package body Audio is

   use type Interfaces.Unsigned_32;

   CPU_Frequency : constant := 100_000_000;
   --  SYSCLK in Hz, see light_tasking_stm32f4xx settings in alire.toml

   Nanoseconds_Per_Cycle : constant := 1_000_000_000 / CPU_Frequency;

   Capture_Priority : constant System.Interrupt_Priority :=
     System.Interrupt_Priority'Last - 1;
   --  Priority of I2S and DMA interrupts

   package First_Bus is new STM32.I2S.DMA_I2S_4 (Capture_Priority);
   package Second_Bus is new STM32.I2S.DMA_I2S_5 (Capture_Priority);

   Half_Length : constant := Mic_Array.Packets.Bus_Frames'Length;
   --  Half-words of one bus in one packet

   type Half_Index is range 1 .. 2;

   type Bus_Halves is array (Half_Index) of Mic_Array.Packets.Bus_Frames;
   --  Circular DMA buffer of one bus, each half goes to a packet

   First_Halves  : Bus_Halves;
   Second_Halves : Bus_Halves;

   First_Buffer  : STM32.I2S.Unsigned_16_Array (1 .. 2 * Half_Length)
     with Import, Address => First_Halves'Address;
   Second_Buffer : STM32.I2S.Unsigned_16_Array (1 .. 2 * Half_Length)
     with Import, Address => Second_Halves'Address;
   --  The same buffers as the driver sees them

   Half_Ready : aliased Ada.Synchronous_Task_Control.Suspension_Object;
   --  Set by both buses each time a half is filled

   package Suspension_Object_Callbacks is new
     A0B.Callbacks.Generic_Subprogram
       (Ada.Synchronous_Task_Control.Suspension_Object,
        Ada.Synchronous_Task_Control.Set_True);

   Started : Ada.Synchronous_Task_Control.Suspension_Object;
   --  Set by Start to let the Sender task run

   Actual_Sample_Rate : Natural := 0;

   protected Starter
     with Interrupt_Priority => System.Interrupt_Priority'Last
   is
      procedure Enable_Both_Buses (Offset : out HAL.UInt32);
      --  Enable the first, then the second bus with nothing in between.
      --  Offset is the number of CPU cycles between both enables.
   end Starter;

   protected Counters is
      procedure Add_Packet (Lost : Interfaces.Unsigned_32);
      procedure Add_Restart;
      function Get return Statistics;
   private
      Value : Statistics := (others => 0);
   end Counters;

   task Sender
     with Priority => System.Priority'Last,
          Storage_Size => 8 * 1024;
   --  Wait for filled halves of the buffers, encode and send packets

   procedure Start_Capture (Bus_Offset : out Interfaces.Integer_32);
   --  Start both buses in sync. Bus_Offset is in nanoseconds.

   --------------
   -- Counters --
   --------------

   protected body Counters is

      ----------------
      -- Add_Packet --
      ----------------

      procedure Add_Packet (Lost : Interfaces.Unsigned_32) is
      begin
         Value.Packets := Value.Packets + 1;
         Value.Lost := Value.Lost + Lost;
      end Add_Packet;

      -----------------
      -- Add_Restart --
      -----------------

      procedure Add_Restart is
      begin
         Value.Restarts := Value.Restarts + 1;
      end Add_Restart;

      ---------
      -- Get --
      ---------

      function Get return Statistics is (Value);

   end Counters;

   --------------------
   -- Get_Statistics --
   --------------------

   function Get_Statistics return Statistics is (Counters.Get);

   ----------------
   -- Initialize --
   ----------------

   procedure Initialize (Success : out Boolean) is
      Second_Actual : Natural;
   begin
      First_Bus.Configure
        (CK        => (STM32.PB, 13),
         WS        => (STM32.PB, 12),
         SD        => (STM32.PA, 1),
         Frequency => Sample_Rate,
         Actual    => Actual_Sample_Rate,
         Format    => STM32.I2S.Data_24);

      Second_Bus.Configure
        (CK        => (STM32.PB, 0),
         WS        => (STM32.PB, 1),
         SD        => (STM32.PA, 10),
         Frequency => Sample_Rate,
         Actual    => Second_Actual,
         Format    => STM32.I2S.Data_24);

      Success := Actual_Sample_Rate > 0
        and then Actual_Sample_Rate = Second_Actual;

      if Success then
         Console.Put_Line ("Sample rate" & Actual_Sample_Rate'Image);
      else
         Console.Put_Line
           ("I2S configuration failed:"
            & Actual_Sample_Rate'Image & Second_Actual'Image);
      end if;

      Cortex_M.DWT.Enable_DWT_Unit;
      Cortex_M_SVD.DWT.DWT_Periph.CTRL.CYCCNTENA := True;
   end Initialize;

   ------------
   -- Sender --
   ------------

   task body Sender is
      Data          : Mic_Array.Packets.Packet;
      Header        : Mic_Array.Packets.Header;
      Processed     : Interfaces.Unsigned_32 := 0;
      --  Number of the last half sent in this capture
      Sequence_Base : Interfaces.Unsigned_32 := 0;
      --  Sequence of the last packet of previous captures
   begin
      Ada.Synchronous_Task_Control.Suspend_Until_True (Started);

      Header.Sample_Rate := Interfaces.Unsigned_32 (Actual_Sample_Rate);
      Header.Restarted := True;
      Start_Capture (Header.Bus_Offset);

      loop
         Ada.Synchronous_Task_Control.Suspend_Until_True (Half_Ready);

         if First_Bus.Has_Error or Second_Bus.Has_Error then
            First_Bus.Stop;
            Second_Bus.Stop;
            Counters.Add_Restart;
            Sequence_Base := Sequence_Base + Processed;
            Processed := 0;
            Header.Restarted := True;
            Start_Capture (Header.Bus_Offset);

         else
            declare
               First_Count  : constant Interfaces.Unsigned_32 :=
                 First_Bus.Completed_Halves;
               Second_Count : constant Interfaces.Unsigned_32 :=
                 Second_Bus.Completed_Halves;
               Completed    : constant Interfaces.Unsigned_32 :=
                 Interfaces.Unsigned_32'Min (First_Count, Second_Count);
               --  Halves filled by both buses
               Half         : constant Half_Index :=
                 (if Completed mod 2 = 1 then 1 else 2);
               --  The latest filled half, the other one is being filled
            begin
               --  Nothing to do when only one bus has filled the half yet
               if Completed > Processed then
                  Header.Sequence := Sequence_Base + Completed;
                  Header.Bus_Mismatch :=
                    Interfaces.Unsigned_32'Max (First_Count, Second_Count)
                      - Completed > 1;

                  Mic_Array.Packets.Encode
                    (Value      => Header,
                     First_Bus  => First_Halves (Half),
                     Second_Bus => Second_Halves (Half),
                     Result     => Data);

                  --  Halves overwritten before we got them
                  Counters.Add_Packet (Lost => Completed - Processed - 1);
                  Processed := Completed;
                  Header.Restarted := False;

                  Network.Send (Data);
               end if;
            end;
         end if;
      end loop;
   end Sender;

   -----------
   -- Start --
   -----------

   procedure Start is
   begin
      Ada.Synchronous_Task_Control.Set_True (Started);
   end Start;

   -------------------
   -- Start_Capture --
   -------------------

   procedure Start_Capture (Bus_Offset : out Interfaces.Integer_32) is
      On_Half : constant A0B.Callbacks.Callback :=
        Suspension_Object_Callbacks.Create_Callback (Half_Ready);
      use type HAL.UInt32;

      Cycles  : HAL.UInt32;
   begin
      First_Bus.Start_Continuous_Reading
        (First_Buffer, On_Half, Enable => False);
      Second_Bus.Start_Continuous_Reading
        (Second_Buffer, On_Half, Enable => False);
      Starter.Enable_Both_Buses (Cycles);
      Bus_Offset := Interfaces.Integer_32 (Cycles * Nanoseconds_Per_Cycle);
   end Start_Capture;

   -------------
   -- Starter --
   -------------

   protected body Starter is

      -----------------------
      -- Enable_Both_Buses --
      -----------------------

      procedure Enable_Both_Buses (Offset : out HAL.UInt32) is
         use type HAL.UInt32;

         First_Time  : HAL.UInt32;
         Second_Time : HAL.UInt32;
      begin
         First_Time := Cortex_M_SVD.DWT.DWT_Periph.CYCCNT;
         First_Bus.Enable;
         Second_Time := Cortex_M_SVD.DWT.DWT_Periph.CYCCNT;
         Second_Bus.Enable;
         Offset := Second_Time - First_Time;
      end Enable_Both_Buses;

   end Starter;

end Audio;
