-- ============================================================
--  ALU: operaciones de RV32I y de la extensión M (mul/div/rem)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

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
        variable sa, sb    : signed(31 downto 0);
        variable ua, ub    : unsigned(31 downto 0);
        variable desp      : natural range 0 to 31;
        variable prod_ss   : signed(63 downto 0);
        variable prod_uu   : unsigned(63 downto 0);
        variable prod_su   : signed(64 downto 0);
        variable r         : palabra;
    begin
        sa := signed(a);
        sb := signed(b);
        ua := unsigned(a);
        ub := unsigned(b);
        desp := to_integer(ub(4 downto 0));
        r := CERO;
        case operacion is
            when ALU_ADD  => r := std_logic_vector(sa + sb);
            when ALU_SUB  => r := std_logic_vector(sa - sb);
            when ALU_SLL  => r := std_logic_vector(shift_left(ua, desp));
            when ALU_SRL  => r := std_logic_vector(shift_right(ua, desp));
            when ALU_SRA  => r := std_logic_vector(shift_right(sa, desp));
            when ALU_XOR  => r := a xor b;
            when ALU_OR   => r := a or b;
            when ALU_AND  => r := a and b;
            when ALU_SLT  =>
                if sa < sb then r := x"00000001"; end if;
            when ALU_SLTU =>
                if ua < ub then r := x"00000001"; end if;
            when ALU_MUL =>
                prod_ss := sa * sb;
                r := std_logic_vector(prod_ss(31 downto 0));
            when ALU_MULH =>
                prod_ss := sa * sb;
                r := std_logic_vector(prod_ss(63 downto 32));
            when ALU_MULHU =>
                prod_uu := ua * ub;
                r := std_logic_vector(prod_uu(63 downto 32));
            when ALU_MULHSU =>
                prod_su := sa * signed('0' & ub);
                r := std_logic_vector(prod_su(63 downto 32));
            -- División: casos especiales definidos por la especificación RISC-V
            when ALU_DIV =>
                if ub = 0 then
                    r := (others => '1');                          -- x / 0 = -1
                elsif a = x"80000000" and b = x"FFFFFFFF" then
                    r := a;                                        -- desbordamiento
                else
                    r := std_logic_vector(sa / sb);                -- trunca hacia cero
                end if;
            when ALU_DIVU =>
                if ub = 0 then r := (others => '1');
                else r := std_logic_vector(ua / ub); end if;
            when ALU_REM =>
                if ub = 0 then
                    r := a;                                        -- x % 0 = x
                elsif a = x"80000000" and b = x"FFFFFFFF" then
                    r := CERO;
                else
                    r := std_logic_vector(sa rem sb);              -- signo del dividendo
                end if;
            when ALU_REMU =>
                if ub = 0 then r := a;
                else r := std_logic_vector(ua rem ub); end if;
            when ALU_PASA_B => r := b;
            when others => r := CERO;
        end case;
        resultado <= r;
    end process;
end architecture;
