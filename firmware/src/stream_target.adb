--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
----------------------------------------------------------------

package body Stream_Target is
   function Host return String is ($MIC_ARRAY_HOST);
   function Port return Positive is ($MIC_ARRAY_PORT);
end Stream_Target;
