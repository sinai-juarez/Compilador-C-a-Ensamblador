-- ============================================================
--  Extensión del inmediato de 16 bits a 32:
--    andi, ori, xori -> con ceros
--    lui             -> inmediato en los 16 bits altos
--    el resto        -> con signo (addiu, slti, lw, sw, beq...)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity extension_inmediato is
    port (
        instr     : in  palabra;
        inmediato : out palabra
    );
end entity;

architecture comportamiento of extension_inmediato is
begin
    process (instr)
        variable opcode : std_logic_vector(5 downto 0);
        variable imm16  : std_logic_vector(15 downto 0);
    begin
        opcode := instr(31 downto 26);
        imm16  := instr(15 downto 0);
        case opcode is
            when "001100" | "001101" | "001110" =>          -- andi, ori, xori
                inmediato <= x"0000" & imm16;
            when "001111" =>                                -- lui
                inmediato <= imm16 & x"0000";
            when others =>
                inmediato <= std_logic_vector(resize(signed(imm16), 32));
        end case;
    end process;
end architecture;
