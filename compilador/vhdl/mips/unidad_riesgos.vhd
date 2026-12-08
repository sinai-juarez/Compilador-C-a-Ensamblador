-- ============================================================
--  Unidad de detección de riesgos (Hazard detection unit), etapa ID.
--  Genera 'detener' (stall): el PC y IF/ID se congelan y en ID/EX
--  se inserta una burbuja.
--
--  Casos:
--   1. Load-use: la instrucción en EX es una carga (lw) y la de ID usa
--      su resultado. Ejemplo:   lw  $3, 0($1)
--                               add $4, $3, $2   <- 1 ciclo de espera
--   2. Salto en ID: los saltos se resuelven en ID (comparador '='), así que
--      sus operandos deben estar listos en ID:
--        - si los produce la instrucción en EX (aún no calculada)  -> esperar
--        - si los produce una carga que está en MEM                -> esperar
--      (si el productor está en MEM y no es carga, se adelanta desde EX/MEM;
--       si está en WB, lo resuelve el bypass del banco de registros)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

entity unidad_riesgos is
    port (
        rs1, rs2           : in  dir_reg;     -- rs, rt
        usa_rs1, usa_rs2   : in  std_logic;
        es_salto_id        : in  std_logic;     -- beq/bne/... o jr/jalr en ID
        id_ex_mem_read     : in  std_logic;
        id_ex_reg_write    : in  std_logic;
        id_ex_rd           : in  dir_reg;
        ex_mem_mem_read    : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        detener            : out std_logic
    );
end entity;

architecture comportamiento of unidad_riesgos is
    signal dep_ex, dep_mem : std_logic;
begin
    -- ¿La instrucción en ID lee el registro que escribe la de EX / la de MEM?
    dep_ex  <= '1' when id_ex_rd /= "00000" and
                        ((usa_rs1 = '1' and id_ex_rd = rs1) or (usa_rs2 = '1' and id_ex_rd = rs2))
               else '0';
    dep_mem <= '1' when ex_mem_rd /= "00000" and
                        ((usa_rs1 = '1' and ex_mem_rd = rs1) or (usa_rs2 = '1' and ex_mem_rd = rs2))
               else '0';

    detener <= '1' when (id_ex_mem_read = '1' and dep_ex = '1') or                         -- load-use
                        (es_salto_id = '1' and id_ex_reg_write = '1' and dep_ex = '1') or   -- salto tras ALU
                        (es_salto_id = '1' and ex_mem_mem_read = '1' and dep_mem = '1')     -- salto tras carga
               else '0';
end architecture;
