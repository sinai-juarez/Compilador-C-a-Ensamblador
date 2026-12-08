-- ============================================================
--  ALU ARM: las 16 operaciones de procesamiento de datos, mul, movt
--  y sxtb. Calcula también las banderas N Z C V.
--    - aritméticas (add, sub, cmp, adc...): C y V del sumador
--    - lógicas (and, orr, mov...):          C del desplazador, V sin cambio
--  Restar: a - b = a + not(b) + 1  (C = 1 significa "sin préstamo")
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity alu is
    port (
        a, b       : in  palabra;       -- b ya pasó por el desplazador (o es un inmediato)
        inm        : in  palabra;       -- inmediato (para movt)
        operacion  : in  op_alu;
        c_in       : in  std_logic;     -- bandera C actual (adc, sbc, rsc)
        c_desp     : in  std_logic;     -- acarreo del desplazador / inmediato rotado
        v_in       : in  std_logic;     -- bandera V actual
        resultado  : out palabra;
        n, z, c, v : out std_logic
    );
end entity;

architecture comportamiento of alu is
begin
    process (a, b, inm, operacion, c_in, c_desp, v_in)
        variable x, y   : unsigned(31 downto 0);
        variable cin    : unsigned(0 downto 0);
        variable suma   : unsigned(32 downto 0);
        variable r      : palabra;
        variable cr, vr : std_logic;
        variable aritm  : boolean;
        variable prod   : unsigned(63 downto 0);
    begin
        aritm := true;
        x := unsigned(a);
        y := unsigned(b);
        cin := "0";
        -- Operandos del sumador según la operación
        case operacion is
            when ALU_SUB | ALU_CMP => y := not unsigned(b); cin := "1";
            when ALU_RSB           => x := unsigned(b); y := not unsigned(a); cin := "1";
            when ALU_ADD | ALU_CMN => null;
            when ALU_ADC           => cin(0) := c_in;
            when ALU_SBC           => y := not unsigned(b); cin(0) := c_in;
            when ALU_RSC           => x := unsigned(b); y := not unsigned(a); cin(0) := c_in;
            when others            => aritm := false;
        end case;
        suma := ('0' & x) + ('0' & y) + cin;

        cr := c_desp;
        vr := v_in;
        if aritm then
            r  := std_logic_vector(suma(31 downto 0));
            cr := suma(32);
            vr := (x(31) xnor y(31)) and (x(31) xor suma(31));     -- desbordamiento con signo
        else
            case operacion is
                when ALU_AND | ALU_TST => r := a and b;
                when ALU_EOR | ALU_TEQ => r := a xor b;
                when ALU_ORR           => r := a or b;
                when ALU_MOV           => r := b;
                when ALU_BIC           => r := a and not b;
                when ALU_MVN           => r := not b;
                when ALU_MUL =>
                    prod := unsigned(a) * unsigned(b);
                    r := std_logic_vector(prod(31 downto 0));
                    cr := c_in;
                when ALU_MOVT          => r := inm(15 downto 0) & b(15 downto 0);
                when ALU_SXTB          => r := std_logic_vector(resize(signed(b(7 downto 0)), 32));
                when others            => r := CERO;
            end case;
        end if;

        resultado <= r;
        n <= r(31);
        if r = CERO then z <= '1'; else z <= '0'; end if;
        c <= cr;
        v <= vr;
    end process;
end architecture;
