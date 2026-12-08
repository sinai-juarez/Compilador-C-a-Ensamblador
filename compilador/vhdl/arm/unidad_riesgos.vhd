-- ============================================================
--  Unidad de detección de riesgos (Hazard detection unit), etapa ID.
--   1. Load-use: la instrucción en EX es un ldr y la de ID usa su resultado.
--   2. bx en ID: necesita el registro destino ya calculado:
--        - si lo produce la instrucción en EX                -> esperar
--        - si lo produce un ldr que está en MEM              -> esperar
--   (Los saltos condicionales b<cond> no esperan: las banderas se
--    adelantan desde EX hacia ID.)
--  Para la instrucción en EX se usa reg_write sin evaluar su condición
--  (todavía no se conoce), lo que a lo sumo provoca una espera de más.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.arm_pkg.all;

entity unidad_riesgos is
    port (
        ra, rb             : in  dir_reg;
        usa_ra, usa_rb     : in  std_logic;
        es_salto_reg       : in  std_logic;     -- bx en ID
        id_ex_mem_read     : in  std_logic;
        id_ex_reg_write    : in  std_logic;
        id_ex_rd           : in  dir_reg;
        ex_mem_mem_read    : in  std_logic;
        ex_mem_reg_write   : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        detener            : out std_logic
    );
end entity;

architecture comportamiento of unidad_riesgos is
    signal dep_ex, dep_mem : std_logic;
begin
    dep_ex  <= '1' when id_ex_reg_write = '1' and
                        ((usa_ra = '1' and id_ex_rd = ra) or (usa_rb = '1' and id_ex_rd = rb))
               else '0';
    dep_mem <= '1' when ex_mem_reg_write = '1' and
                        ((usa_ra = '1' and ex_mem_rd = ra) or (usa_rb = '1' and ex_mem_rd = rb))
               else '0';

    detener <= '1' when (id_ex_mem_read = '1' and dep_ex = '1') or                 -- load-use
                        (es_salto_reg = '1' and dep_ex = '1') or                     -- bx tras ALU
                        (es_salto_reg = '1' and ex_mem_mem_read = '1' and dep_mem = '1')  -- bx tras ldr
               else '0';
end architecture;
