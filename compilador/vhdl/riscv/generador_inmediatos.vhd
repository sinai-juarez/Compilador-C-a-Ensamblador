-- ============================================================
--  Imm Gen: extrae y extiende el signo del inmediato según el formato
--  I (cargas, aritmética con inmediato, jalr), S, B, U y J.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

entity generador_inmediatos is
    port (
        instr     : in  palabra;
        inmediato : out palabra
    );
end entity;

architecture comportamiento of generador_inmediatos is
begin
    process (instr)
        variable imm_s : std_logic_vector(11 downto 0);
        variable imm_b : std_logic_vector(12 downto 0);
        variable imm_j : std_logic_vector(20 downto 0);
        variable opcode : std_logic_vector(6 downto 0);
    begin
        opcode := instr(6 downto 0);
        imm_s := instr(31 downto 25) & instr(11 downto 7);
        imm_b := instr(31) & instr(7) & instr(30 downto 25) & instr(11 downto 8) & '0';
        imm_j := instr(31) & instr(19 downto 12) & instr(20) & instr(30 downto 21) & '0';
        -- resize(signed(..), 32) extiende el signo hasta 32 bits
        case opcode is
            when "0100011" =>                                       -- S: sw, sb, sh
                inmediato <= std_logic_vector(resize(signed(imm_s), 32));
            when "1100011" =>                                       -- B: beq, bne...
                inmediato <= std_logic_vector(resize(signed(imm_b), 32));
            when "0110111" | "0010111" =>                           -- U: lui, auipc
                inmediato <= instr(31 downto 12) & x"000";
            when "1101111" =>                                       -- J: jal
                inmediato <= std_logic_vector(resize(signed(imm_j), 32));
            when others =>                                          -- I
                inmediato <= std_logic_vector(resize(signed(instr(31 downto 20)), 32));
        end case;
    end process;
end architecture;
