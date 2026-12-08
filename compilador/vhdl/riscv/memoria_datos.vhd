-- ============================================================
--  Memoria de datos: RAM de 64 KB (16384 palabras), little-endian.
--  Solo se usan los 16 bits bajos de la dirección, así que los datos
--  en 0x10010000 quedan al inicio y la pila (que crece hacia abajo
--  desde 0x10020000) al final.
--  Lectura combinacional; escritura en el flanco de subida.
--  tam (funct3): 000 byte, 001 media palabra, 010 palabra,
--                100 byte sin signo, 101 media palabra sin signo.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;
use work.programa_pkg.all;

entity memoria_datos is
    port (
        clk          : in  std_logic;
        direccion    : in  palabra;
        dato_entrada : in  palabra;
        leer         : in  std_logic;
        escribir     : in  std_logic;
        tam          : in  std_logic_vector(2 downto 0);
        dato_salida  : out palabra
    );
end entity;

architecture comportamiento of memoria_datos is
    signal ram : t_ram := DATOS_INICIALES;
    signal indice : natural range 0 to PALABRAS_RAM - 1;
begin
    indice <= to_integer(unsigned(direccion(15 downto 2)));

    -- Escritura (sb, sh, sw)
    process (clk)
        variable p   : palabra;
        variable t2  : std_logic_vector(1 downto 0);
        variable byt : std_logic_vector(1 downto 0);
    begin
        if rising_edge(clk) then
            if escribir = '1' then
                p := ram(indice);
                t2 := tam(1 downto 0);
                byt := direccion(1 downto 0);
                case t2 is
                    when "00" =>                                           -- sb
                        case byt is
                            when "00"   => p(7 downto 0)   := dato_entrada(7 downto 0);
                            when "01"   => p(15 downto 8)  := dato_entrada(7 downto 0);
                            when "10"   => p(23 downto 16) := dato_entrada(7 downto 0);
                            when others => p(31 downto 24) := dato_entrada(7 downto 0);
                        end case;
                    when "01" =>                                           -- sh
                        if direccion(1) = '0' then p(15 downto 0)  := dato_entrada(15 downto 0);
                        else                       p(31 downto 16) := dato_entrada(15 downto 0);
                        end if;
                    when others =>                                         -- sw
                        p := dato_entrada;
                end case;
                ram(indice) <= p;
            end if;
        end if;
    end process;

    -- Lectura (lb, lh, lw, lbu, lhu)
    process (ram, indice, direccion, tam, leer)
        variable p : palabra;
        variable b : std_logic_vector(7 downto 0);
        variable h : std_logic_vector(15 downto 0);
        variable byt : std_logic_vector(1 downto 0);
    begin
        p := ram(indice);
        byt := direccion(1 downto 0);
        case byt is
            when "00"   => b := p(7 downto 0);
            when "01"   => b := p(15 downto 8);
            when "10"   => b := p(23 downto 16);
            when others => b := p(31 downto 24);
        end case;
        if direccion(1) = '0' then h := p(15 downto 0); else h := p(31 downto 16); end if;

        if leer = '0' then
            dato_salida <= CERO;
        else
            case tam is
                when "000"  => dato_salida <= std_logic_vector(resize(signed(b), 32));  -- lb
                when "001"  => dato_salida <= std_logic_vector(resize(signed(h), 32));  -- lh
                when "100"  => dato_salida <= x"000000" & b;                 -- lbu
                when "101"  => dato_salida <= x"0000" & h;                   -- lhu
                when others => dato_salida <= p;                             -- lw
            end case;
        end if;
    end process;
end architecture;
