-- ============================================================
--  Unidad de adelantamiento (Forwarding unit), etapa EX.
--    "10" -> desde EX/MEM,  "01" -> desde MEM/WB,  "00" -> banco de registros
--  En ARM r0 es un registro normal, así que no hay caso especial para el
--  registro 0. Una instrucción condicional que no se ejecutó llega con
--  reg_write = '0' y no se adelanta.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.arm_pkg.all;

entity unidad_adelantamiento is
    port (
        id_ex_ra, id_ex_rb : in  dir_reg;
        ex_mem_reg_write   : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        mem_wb_reg_write   : in  std_logic;
        mem_wb_rd          : in  dir_reg;
        adelantar_a        : out std_logic_vector(1 downto 0);
        adelantar_b        : out std_logic_vector(1 downto 0)
    );
end entity;

architecture comportamiento of unidad_adelantamiento is
begin
    adelantar_a <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd = id_ex_ra) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd = id_ex_ra) else
                   "00";
    adelantar_b <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd = id_ex_rb) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd = id_ex_rb) else
                   "00";
end architecture;
