-- ============================================================
--  ALU MIPS. Para los desplazamientos, A es el valor a desplazar (rt)
--  y B la cantidad (shamt o rs).
--  mult/div no pasan por aquí: escriben los registros HI/LO (ver procesador_mips).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity alu is
    port (
        a, b      : in  palabra;
        operacion : in  op_alu;
        resultado : out palabra
    );
end entity;

architecture comportamiento of alu is
begin
    process (a, b, operacion)
        variable desp : natural range 0 to 31;
        variable prod : signed(63 downto 0);
        variable r    : palabra;
    begin
        desp := to_integer(unsigned(b(4 downto 0)));
        r := CERO;
        case operacion is
            when ALU_ADD  => r := std_logic_vector(signed(a) + signed(b));
            when ALU_SUB  => r := std_logic_vector(signed(a) - signed(b));
            when ALU_AND  => r := a and b;
            when ALU_OR   => r := a or b;
            when ALU_XOR  => r := a xor b;
            when ALU_NOR  => r := a nor b;
            when ALU_SLT  =>
                if signed(a) < signed(b) then r := x"00000001"; end if;
            when ALU_SLTU =>
                if unsigned(a) < unsigned(b) then r := x"00000001"; end if;
            when ALU_SLL  => r := std_logic_vector(shift_left(unsigned(a), desp));
            when ALU_SRL  => r := std_logic_vector(shift_right(unsigned(a), desp));
            when ALU_SRA  => r := std_logic_vector(shift_right(signed(a), desp));
            when ALU_MUL  =>
                prod := signed(a) * signed(b);
                r := std_logic_vector(prod(31 downto 0));
            when ALU_PASA_B => r := b;
            when others => r := CERO;
        end case;
        resultado <= r;
    end process;
end architecture;
