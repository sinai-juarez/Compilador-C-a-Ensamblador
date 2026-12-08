-- ============================================================
--  Banco de registros: 32 x 32 bits, x0 siempre vale 0.
--  Escritura en el flanco de subida (etapa WB).
--  Lectura combinacional con "bypass": si en el mismo ciclo WB escribe
--  el registro que ID está leyendo, se entrega el valor nuevo
--  (equivale a escribir en la primera mitad del ciclo y leer en la segunda).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        rs1, rs2      : in  dir_reg;
        dato1, dato2  : out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_a0        : out palabra          -- x10, para ver el resultado del programa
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
                regs(2) <= SP_INICIAL;                          -- sp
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

    reg_a0 <= regs(10);
end architecture;
