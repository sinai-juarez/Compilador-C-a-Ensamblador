-- ============================================================
--  Banco de registros MIPS: 32 x 32 bits, $0 siempre vale 0.
--  Escritura en el flanco de subida (WB) y lectura con bypass
--  (si WB escribe el registro que ID lee, se entrega el valor nuevo).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        rs1, rs2      : in  dir_reg;            -- rs, rt
        dato1, dato2  : out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_v0        : out palabra;            -- $2
        reg_a0        : out palabra             -- $4 (código de salida con syscall 17)
    );
end entity;

architecture comportamiento of banco_registros is
    type t_registros is array (0 to 31) of palabra;
    signal regs : t_registros := (others => CERO);
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                regs <= (others => CERO);
                regs(29) <= SP_INICIAL;                         -- $sp
            elsif escribir = '1' and rd /= "00000" then
                regs(to_integer(unsigned(rd))) <= dato_escritura;
            end if;
        end if;
    end process;

    dato1 <= CERO when rs1 = "00000" else
             dato_escritura when (escribir = '1' and rd = rs1) else
             regs(to_integer(unsigned(rs1)));

    dato2 <= CERO when rs2 = "00000" else
             dato_escritura when (escribir = '1' and rd = rs2) else
             regs(to_integer(unsigned(rs2)));

    reg_v0 <= regs(2);
    reg_a0 <= regs(4);
end architecture;
