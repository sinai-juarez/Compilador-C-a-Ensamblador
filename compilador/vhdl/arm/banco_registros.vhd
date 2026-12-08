-- ============================================================
--  Banco de registros ARM: r0..r14 (r13 = sp, r14 = lr).
--  A diferencia de RISC-V y MIPS, r0 es un registro normal.
--  r15 (pc) no se guarda aquí: leerlo da PC + 8 (se resuelve en ID).
--  Escritura en el flanco de subida (WB) y lectura con bypass.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        ra, rb        : in  dir_reg;
        dato_a, dato_b: out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_r0        : out palabra            -- resultado del programa
    );
end entity;

architecture comportamiento of banco_registros is
    type t_registros is array (0 to 15) of palabra;
    signal regs : t_registros := (others => CERO);
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                regs <= (others => CERO);
                regs(13) <= SP_INICIAL;                         -- sp
            elsif escribir = '1' and rd /= "1111" then
                regs(to_integer(unsigned(rd))) <= dato_escritura;
            end if;
        end if;
    end process;

    dato_a <= dato_escritura when (escribir = '1' and rd = ra) else regs(to_integer(unsigned(ra)));
    dato_b <= dato_escritura when (escribir = '1' and rd = rb) else regs(to_integer(unsigned(rb)));
    reg_r0 <= regs(0);
end architecture;
