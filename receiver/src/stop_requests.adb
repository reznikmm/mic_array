--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
------------------------------------------------------------------

package body Stop_Requests is

   -------------
   -- Handler --
   -------------

   protected body Handler is

      ------------------
      -- Is_Requested --
      ------------------

      function Is_Requested return Boolean is (Requested);

      -------------
      -- Request --
      -------------

      procedure Request is
      begin
         Requested := True;
      end Request;

   end Handler;

end Stop_Requests;
