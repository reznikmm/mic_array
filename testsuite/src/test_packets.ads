--  SPDX-FileCopyrightText: 2026 Max Reznik <reznikmm@gmail.com>
--
--  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

with Trendy_Test;

package Test_Packets is

   procedure Test_Header (Op : in out Trendy_Test.Operation'Class);
   --  Encode and decode header fields, check the byte layout

   procedure Test_Samples (Op : in out Trendy_Test.Operation'Class);
   --  Check placement and sign of 24-bit samples

   procedure Test_IPv4_Address (Op : in out Trendy_Test.Operation'Class);
   --  Parse valid and invalid IPv4 address texts

end Test_Packets;
