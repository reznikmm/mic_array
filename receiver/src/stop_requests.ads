--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

--  Catch Ctrl-C (SIGINT) to stop the recording and finish the WAV file

pragma Unreserve_All_Interrupts;
--  GNAT reserves SIGINT unless this configuration pragma is given

with Ada.Interrupts.Names;

package Stop_Requests is

   protected Handler is

      function Is_Requested return Boolean;
      --  Ctrl-C was pressed

   private

      procedure Request
        with Attach_Handler => Ada.Interrupts.Names.SIGINT;

      Requested : Boolean := False;

   end Handler;

end Stop_Requests;
