-- ============================================================
--  Memoria de instrucciones (ROM). El programa empieza en BASE_TEXTO
--  (0x00400000, como en MARS); su contenido está en programa_pkg.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;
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
        variable desplazamiento : unsigned(31 downto 0);
        variable indice         : natural;
    begin
        desplazamiento := unsigned(direccion) - unsigned(BASE_TEXTO);
        indice := to_integer(desplazamiento(31 downto 2));
        if unsigned(direccion) >= unsigned(BASE_TEXTO) and indice < NUM_INSTRUCCIONES then
            instr <= PROGRAMA(indice);
        else
            instr <= NOP;
        end if;
    end process;
end architecture;
