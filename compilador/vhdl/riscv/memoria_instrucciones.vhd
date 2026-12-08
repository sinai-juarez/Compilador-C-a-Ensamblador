-- ============================================================
--  Memoria de instrucciones (ROM). El contenido es el programa
--  compilado, definido en programa_pkg (generado por el compilador).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;
use work.programa_pkg.all;

entity memoria_instrucciones is
    port (
        direccion : in  palabra;
        instr     : out palabra
    );
end entity;

architecture comportamiento of memoria_instrucciones is
begin
    process (direccion)
        variable indice : natural;
    begin
        indice := to_integer(unsigned(direccion(31 downto 2)));
        if indice < NUM_INSTRUCCIONES then
            instr <= PROGRAMA(indice);
        else
            instr <= NOP;
        end if;
    end process;
end architecture;
