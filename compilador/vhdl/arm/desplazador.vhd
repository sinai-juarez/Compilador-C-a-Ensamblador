-- ============================================================
--  Barrel shifter de ARM: desplaza el operando B antes de la ALU
--  y calcula el acarreo de salida (usado por lsls, adc...).
--    tipo: 00 LSL, 01 LSR, 10 ASR, 11 ROR
--    Con cantidad inmediata 0:  LSL #0 = sin cambio,
--                               LSR/ASR #0 = #32,  ROR #0 = RRX
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity desplazador is
    port (
        valor        : in  palabra;
        tipo         : in  std_logic_vector(1 downto 0);
        cantidad     : in  std_logic_vector(7 downto 0);   -- imm5 o Rs[7:0]
        por_registro : in  std_logic;
        carry_in     : in  std_logic;
        resultado    : out palabra;
        carry_out    : out std_logic
    );
end entity;

architecture comportamiento of desplazador is
begin
    process (valor, tipo, cantidad, por_registro, carry_in)
        variable n : natural range 0 to 255;
        variable u : unsigned(31 downto 0);
        variable r : unsigned(31 downto 0);
        variable c : std_logic;
    begin
        u := unsigned(valor);
        n := to_integer(unsigned(cantidad));
        r := u;
        c := carry_in;
        if por_registro = '0' and n = 0 then
            case tipo is
                when "00" => null;                                       -- LSL #0
                when "01" => r := (others => '0'); c := u(31);            -- LSR #32
                when "10" => r := (others => u(31)); c := u(31);          -- ASR #32
                when others =>                                           -- RRX
                    r := carry_in & u(31 downto 1); c := u(0);
            end case;
        elsif n /= 0 then
            case tipo is
                when "00" =>                                             -- LSL
                    if n < 32 then
                        r := shift_left(u, n); c := u(32 - n);
                    elsif n = 32 then
                        r := (others => '0'); c := u(0);
                    else
                        r := (others => '0'); c := '0';
                    end if;
                when "01" =>                                             -- LSR
                    if n < 32 then
                        r := shift_right(u, n); c := u(n - 1);
                    elsif n = 32 then
                        r := (others => '0'); c := u(31);
                    else
                        r := (others => '0'); c := '0';
                    end if;
                when "10" =>                                             -- ASR
                    if n < 32 then
                        r := unsigned(shift_right(signed(u), n)); c := u(n - 1);
                    else
                        r := (others => u(31)); c := u(31);
                    end if;
                when others =>                                           -- ROR
                    if n mod 32 = 0 then
                        c := u(31);
                    else
                        r := rotate_right(u, n mod 32); c := r(31);
                    end if;
            end case;
        end if;
        resultado <= std_logic_vector(r);
        carry_out <= c;
    end process;
end architecture;
