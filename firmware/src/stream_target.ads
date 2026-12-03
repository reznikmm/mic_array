--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

--  UDP destination of audio packets. The values come from MIC_ARRAY_HOST
--  and MIC_ARRAY_PORT environment variables through the preprocessor (see
--  the project file). Run `alr build -- -s` after changing them.

package Stream_Target is
   pragma Pure;

   function Host return String;
   --  IPv4 address in dotted-decimal form, like "192.168.1.10"

   function Port return Positive;
   --  UDP port

end Stream_Target;
