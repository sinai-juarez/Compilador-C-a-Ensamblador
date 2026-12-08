-- ============================================================
--  Procesador RISC-V (RV32IM) segmentado en 5 etapas
--
--     IF  -> búsqueda de la instrucción
--     ID  -> decodificación, lectura de registros, Imm Gen,
--            detección de riesgos y RESOLUCIÓN DE SALTOS (comparador '=')
--     EX  -> ALU con unidad de adelantamiento (forwarding)
--     MEM -> memoria de datos
--     WB  -> escritura en el banco de registros
--
--  Registros de segmentación: IF/ID, ID/EX, EX/MEM, MEM/WB
--
--  Riesgos:
--   - De datos: forwarding desde EX/MEM y MEM/WB hacia EX; load-use -> 1 burbuja.
--   - De control: los saltos se resuelven en ID; si se toma el salto se
--     descarta la instrucción que estaba en IF (IF.Flush) -> 1 ciclo perdido.
--
--  Fin del programa: al llegar 'ecall' a ID se deja de buscar instrucciones;
--  cuando llega a WB se activa 'terminado' y 'resultado' muestra a0 (x10).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;
use work.programa_pkg.all;

entity procesador_riscv is
    port (
        clk, reset      : in  std_logic;
        terminado       : out std_logic;       -- '1' cuando el programa ejecutó ecall
        resultado       : out palabra;         -- valor de a0 (resultado de main)
        pc_actual       : out palabra;         -- para observar en la simulación
        instr_retirada  : out std_logic        -- '1' cada ciclo que una instrucción sale de WB
    );
end entity;

architecture segmentado of procesador_riscv is
    -- ---------- IF ----------
    signal pc, pc_mas4, instr_if: palabra := CERO;
    signal fetch_detenido: std_logic := '0';
    signal fin: std_logic := '0';

    -- ---------- IF/ID ----------
    signal if_id_pc, if_id_instr: palabra := CERO;
    signal if_id_valida: std_logic := '0';

    -- ---------- ID ----------
    signal id_rs1, id_rs2, id_rd: dir_reg := (others => '0');
    signal id_control: t_control := CONTROL_NOP;
    signal id_imm, id_dato1, id_dato2: palabra := CERO;
    signal id_v1, id_v2: palabra := CERO;     -- operandos del comparador (con adelantamiento)
    signal id_condicion, id_tomar: std_logic := '0';
    signal id_destino: palabra := CERO;
    signal id_es_salto: std_logic := '0';
    signal detener: std_logic := '0';

    -- ---------- ID/EX ----------
    signal id_ex_pc, id_ex_dato1, id_ex_dato2, id_ex_imm: palabra := CERO;
    signal id_ex_rs1, id_ex_rs2, id_ex_rd: dir_reg := (others => '0');
    signal id_ex_control: t_control := CONTROL_NOP;

    -- ---------- EX ----------
    signal adelantar_a, adelantar_b: std_logic_vector(1 downto 0) := (others => '0');
    signal ex_fwd_a, ex_fwd_b: palabra := CERO;
    signal ex_op_a, ex_op_b, ex_alu: palabra := CERO;
    signal ex_resultado: palabra := CERO;

    -- ---------- EX/MEM ----------
    signal ex_mem_resultado, ex_mem_dato: palabra := CERO;
    signal ex_mem_rd: dir_reg := (others => '0');
    signal ex_mem_control: t_control := CONTROL_NOP;

    -- ---------- MEM ----------
    signal mem_dato_leido: palabra := CERO;

    -- ---------- MEM/WB ----------
    signal mem_wb_dato_mem, mem_wb_resultado: palabra := CERO;
    signal mem_wb_rd: dir_reg := (others => '0');
    signal mem_wb_control: t_control := CONTROL_NOP;

    -- ---------- WB ----------
    signal wb_dato: palabra := CERO;
    signal wb_escribir: std_logic := '0';
begin
    -- =========================================================
    --  IF: búsqueda
    -- =========================================================
    pc_mas4 <= std_logic_vector(unsigned(pc) + 4);

    mem_instr : entity work.memoria_instrucciones
        port map (direccion => pc, instr => instr_if);

    -- =========================================================
    --  ID: decodificación
    -- =========================================================
    id_rs1 <= if_id_instr(19 downto 15);
    id_rs2 <= if_id_instr(24 downto 20);
    id_rd  <= if_id_instr(11 downto 7);

    control : entity work.unidad_control
        port map (instr => if_id_instr, valida => if_id_valida, control => id_control);

    inmediatos : entity work.generador_inmediatos
        port map (instr => if_id_instr, inmediato => id_imm);

    registros : entity work.banco_registros
        generic map (SP_INICIAL => SP_INICIAL)
        port map (clk => clk, reset => reset,
                  rs1 => id_rs1, rs2 => id_rs2, dato1 => id_dato1, dato2 => id_dato2,
                  escribir => wb_escribir, rd => mem_wb_rd, dato_escritura => wb_dato,
                  reg_a0 => resultado);

    id_es_salto <= id_control.salto_cond or id_control.salto_reg;

    riesgos : entity work.unidad_riesgos
        port map (rs1 => id_rs1, rs2 => id_rs2,
                  usa_rs1 => id_control.usa_rs1, usa_rs2 => id_control.usa_rs2,
                  es_salto_id => id_es_salto,
                  id_ex_mem_read => id_ex_control.mem_read,
                  id_ex_reg_write => id_ex_control.reg_write,
                  id_ex_rd => id_ex_rd,
                  ex_mem_mem_read => ex_mem_control.mem_read,
                  ex_mem_rd => ex_mem_rd,
                  detener => detener);

    -- Adelantamiento hacia el comparador de ID (desde EX/MEM, si no es una carga)
    id_v1 <= ex_mem_resultado when (ex_mem_control.reg_write = '1' and ex_mem_control.mem_read = '0' and
                                    ex_mem_rd /= "00000" and ex_mem_rd = id_rs1) else id_dato1;
    id_v2 <= ex_mem_resultado when (ex_mem_control.reg_write = '1' and ex_mem_control.mem_read = '0' and
                                    ex_mem_rd /= "00000" and ex_mem_rd = id_rs2) else id_dato2;

    -- Comparador de saltos (el bloque '=' del diagrama, extendido a <, >= con y sin signo)
    process (if_id_instr, id_v1, id_v2)
        variable funct3 : std_logic_vector(2 downto 0);
    begin
        funct3 := if_id_instr(14 downto 12);
        case funct3 is
            when "000"  => if id_v1 = id_v2 then id_condicion <= '1'; else id_condicion <= '0'; end if;   -- beq
            when "001"  => if id_v1 /= id_v2 then id_condicion <= '1'; else id_condicion <= '0'; end if;  -- bne
            when "100"  => if signed(id_v1) < signed(id_v2) then id_condicion <= '1'; else id_condicion <= '0'; end if;     -- blt
            when "101"  => if signed(id_v1) >= signed(id_v2) then id_condicion <= '1'; else id_condicion <= '0'; end if;    -- bge
            when "110"  => if unsigned(id_v1) < unsigned(id_v2) then id_condicion <= '1'; else id_condicion <= '0'; end if; -- bltu
            when others => if unsigned(id_v1) >= unsigned(id_v2) then id_condicion <= '1'; else id_condicion <= '0'; end if;-- bgeu
        end case;
    end process;

    -- Dirección destino: PC + inmediato (beq.., jal) o rs1 + inmediato (jalr)
    id_destino <= std_logic_vector(unsigned(id_v1) + unsigned(id_imm)) and x"FFFFFFFE"
                      when id_control.salto_reg = '1'
                  else std_logic_vector(unsigned(if_id_pc) + unsigned(id_imm));

    id_tomar <= '1' when detener = '0' and
                         (id_control.salto = '1' or id_control.salto_reg = '1' or
                          (id_control.salto_cond = '1' and id_condicion = '1'))
                else '0';

    -- =========================================================
    --  EX: ejecución
    -- =========================================================
    adelanto : entity work.unidad_adelantamiento
        port map (id_ex_rs1 => id_ex_rs1, id_ex_rs2 => id_ex_rs2,
                  ex_mem_reg_write => ex_mem_control.reg_write, ex_mem_rd => ex_mem_rd,
                  mem_wb_reg_write => mem_wb_control.reg_write, mem_wb_rd => mem_wb_rd,
                  adelantar_a => adelantar_a, adelantar_b => adelantar_b);

    ex_fwd_a <= ex_mem_resultado when adelantar_a = "10" else
                wb_dato          when adelantar_a = "01" else
                id_ex_dato1;
    ex_fwd_b <= ex_mem_resultado when adelantar_b = "10" else
                wb_dato          when adelantar_b = "01" else
                id_ex_dato2;

    ex_op_a <= id_ex_pc when id_ex_control.alu_src_a = SRC_A_PC else
               CERO     when id_ex_control.alu_src_a = SRC_A_CERO else
               ex_fwd_a;
    ex_op_b <= id_ex_imm when id_ex_control.alu_src_b = '1' else ex_fwd_b;

    unidad_alu : entity work.alu
        port map (a => ex_op_a, b => ex_op_b, operacion => id_ex_control.alu_op, resultado => ex_alu);

    -- jal / jalr guardan la dirección de retorno PC + 4
    ex_resultado <= std_logic_vector(unsigned(id_ex_pc) + 4) when id_ex_control.enlace = '1' else ex_alu;

    -- =========================================================
    --  MEM: memoria de datos
    -- =========================================================
    mem_datos : entity work.memoria_datos
        port map (clk => clk, direccion => ex_mem_resultado, dato_entrada => ex_mem_dato,
                  leer => ex_mem_control.mem_read, escribir => ex_mem_control.mem_write,
                  tam => ex_mem_control.tam_mem, dato_salida => mem_dato_leido);

    -- =========================================================
    --  WB: escritura de resultados
    -- =========================================================
    wb_dato     <= mem_wb_dato_mem when mem_wb_control.mem_to_reg = '1' else mem_wb_resultado;
    wb_escribir <= mem_wb_control.reg_write and not fin;

    -- =========================================================
    --  Registros de segmentación (todos en el flanco de subida)
    -- =========================================================
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                pc             <= DIR_ENTRADA;
                fetch_detenido <= '0';
                fin            <= '0';
                if_id_instr    <= NOP;
                if_id_pc       <= CERO;
                if_id_valida   <= '0';
                id_ex_control  <= CONTROL_NOP;
                ex_mem_control <= CONTROL_NOP;
                mem_wb_control <= CONTROL_NOP;
                id_ex_rd <= "00000"; ex_mem_rd <= "00000"; mem_wb_rd <= "00000";
            elsif fin = '0' then
                -- ----- PC e IF/ID -----
                if detener = '0' then
                    if id_tomar = '1' then
                        pc <= id_destino;                         -- salto tomado
                    elsif fetch_detenido = '0' and id_control.ecall = '0' then
                        pc <= pc_mas4;
                    end if;

                    if id_tomar = '1' or id_control.ecall = '1' or fetch_detenido = '1' then
                        if_id_instr  <= NOP;                       -- IF.Flush
                        if_id_valida <= '0';
                    else
                        if_id_instr  <= instr_if;
                        if_id_pc     <= pc;
                        if_id_valida <= '1';
                    end if;

                    if id_control.ecall = '1' then
                        fetch_detenido <= '1';                     -- ya no se buscan más instrucciones
                    end if;
                end if;
                -- (si detener = '1', el PC y IF/ID conservan su valor)

                -- ----- ID/EX -----
                id_ex_pc    <= if_id_pc;
                id_ex_dato1 <= id_dato1;
                id_ex_dato2 <= id_dato2;
                id_ex_imm   <= id_imm;
                id_ex_rs1   <= id_rs1;
                id_ex_rs2   <= id_rs2;
                id_ex_rd    <= id_rd;
                if detener = '1' then
                    id_ex_control <= CONTROL_NOP;                  -- burbuja
                    id_ex_rd      <= "00000";
                else
                    id_ex_control <= id_control;
                end if;

                -- ----- EX/MEM -----
                ex_mem_resultado <= ex_resultado;
                ex_mem_dato      <= ex_fwd_b;
                ex_mem_rd        <= id_ex_rd;
                ex_mem_control   <= id_ex_control;

                -- ----- MEM/WB -----
                mem_wb_dato_mem  <= mem_dato_leido;
                mem_wb_resultado <= ex_mem_resultado;
                mem_wb_rd        <= ex_mem_rd;
                mem_wb_control   <= ex_mem_control;

                -- ----- Fin del programa: ecall llegó a WB -----
                if mem_wb_control.ecall = '1' then
                    fin <= '1';
                end if;
            end if;
        end if;
    end process;

    terminado      <= fin;
    pc_actual      <= pc;
    instr_retirada <= mem_wb_control.valida and not fin;
end architecture;
