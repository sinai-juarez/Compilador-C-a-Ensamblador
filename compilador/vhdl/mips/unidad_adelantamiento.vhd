-- ============================================================
--  Unidad de adelantamiento (Forwarding unit), etapa EX.
--  Si un operando de la instrucción en EX lo está produciendo una
--  instrucción anterior que aún no llega a WB, se toma el valor de:
--    "10" -> registro EX/MEM   (instrucción inmediatamente anterior)
--    "01" -> registro MEM/WB   (dos instrucciones antes)
--    "00" -> banco de registros (sin riesgo)
--  EX/MEM tiene prioridad porque es el valor más reciente.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

entity unidad_adelantamiento is
    port (
        id_ex_rs1, id_ex_rs2 : in  dir_reg;     -- rs, rt de la instrucción en EX
        ex_mem_reg_write     : in  std_logic;
        ex_mem_rd            : in  dir_reg;
        mem_wb_reg_write     : in  std_logic;
        mem_wb_rd            : in  dir_reg;
        adelantar_a          : out std_logic_vector(1 downto 0);
        adelantar_b          : out std_logic_vector(1 downto 0)
    );
end entity;

architecture comportamiento of unidad_adelantamiento is
begin
    adelantar_a <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd /= "00000" and ex_mem_rd = id_ex_rs1) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd /= "00000" and mem_wb_rd = id_ex_rs1) else
                   "00";

    adelantar_b <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd /= "00000" and ex_mem_rd = id_ex_rs2) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd /= "00000" and mem_wb_rd = id_ex_rs2) else
                   "00";
end architecture;
