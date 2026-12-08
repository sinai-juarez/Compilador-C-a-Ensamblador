-- ============================================================
--  Banco de pruebas (testbench): genera el reloj y el reset, ejecuta
--  el programa hasta 'svc' y muestra el resultado de main (r0),
--  los ciclos, las instrucciones ejecutadas y el CPI.
--
--  Con GHDL:
--     ghdl -a --std=08 programa_arm.vhd
--     ghdl -e --std=08 tb_procesador_arm
--     ghdl -r --std=08 tb_procesador_arm --wave=ondas.ghw   (ver con GTKWave)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity tb_procesador_arm is
end entity;

architecture prueba of tb_procesador_arm is
    constant PERIODO     : time := 10 ns;
    constant MAX_CICLOS  : natural := 5_000_000;

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal terminado      : std_logic;
    signal resultado      : palabra;
    signal banderas       : std_logic_vector(3 downto 0);
    signal pc_actual      : palabra;
    signal instr_retirada : std_logic;
    signal simulando      : boolean := true;
begin
    cpu : entity work.procesador_arm
        port map (clk => clk, reset => reset, terminado => terminado, resultado => resultado, banderas => banderas,
                  pc_actual => pc_actual, instr_retirada => instr_retirada);

    clk <= not clk after PERIODO / 2 when simulando else '0';

    process
        variable ciclos, instrucciones : natural := 0;
    begin
        reset <= '1';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        loop
            wait until rising_edge(clk);
            ciclos := ciclos + 1;
            if instr_retirada = '1' then
                instrucciones := instrucciones + 1;
            end if;
            exit when terminado = '1' or ciclos >= MAX_CICLOS;
        end loop;

        if terminado = '1' then
            report "Programa terminado. Resultado (r0) = " &
                   integer'image(to_integer(signed(resultado)));
            report "Ciclos = " & integer'image(ciclos) &
                   ", instrucciones = " & integer'image(instrucciones) &
                   ", CPI x100 = " & integer'image((ciclos * 100) / instrucciones);
        else
            report "El programa no terminó en " & integer'image(MAX_CICLOS) & " ciclos" severity error;
        end if;
        simulando <= false;
        wait;
    end process;
end architecture;
