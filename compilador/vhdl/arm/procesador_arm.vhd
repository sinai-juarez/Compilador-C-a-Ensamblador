-- ============================================================
--  Procesador ARM (ARMv7, modo ARM de 32 bits) segmentado en 5 etapas
--
--     IF  -> búsqueda de la instrucción
--     ID  -> decodificación, lectura de registros, detección de riesgos
--            y RESOLUCIÓN DE SALTOS (b<cond>, bl, bx)
--     EX  -> barrel shifter + ALU, banderas NZCV, ejecución condicional,
--            unidad de adelantamiento
--     MEM -> memoria de datos
--     WB  -> escritura en el banco de registros
--
--  Particularidades de ARM:
--   - Toda instrucción tiene condición (eq, ne, lt...). Se evalúa en EX con
--     las banderas; si no se cumple, la instrucción se anula (no escribe
--     registro, memoria ni banderas).
--   - Las banderas se escriben al final de EX. Los saltos condicionales se
--     resuelven en ID, así que las banderas que está calculando EX se
--     ADELANTAN hacia ID (no hace falta esperar al cmp).
--   - Leer r15 (pc) da la dirección de la instrucción + 8.
--   - Saltos tomados: se descarta la instrucción en IF (IF.Flush).
--
--  Fin del programa: 'svc' en ID detiene la búsqueda; en WB activa
--  'terminado'. 'resultado' = r0.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;
use work.programa_pkg.all;

entity procesador_arm is
    port (
        clk, reset      : in  std_logic;
        terminado       : out std_logic;
        resultado       : out palabra;         -- r0
        banderas        : out std_logic_vector(3 downto 0);   -- N Z C V
        pc_actual       : out palabra;
        instr_retirada  : out std_logic
    );
end entity;

architecture segmentado of procesador_arm is
    -- ---------- IF ----------
    signal pc, pc_mas4, instr_if: palabra := CERO;
    signal fetch_detenido, fin: std_logic := '0';

    -- ---------- IF/ID ----------
    signal if_id_pc, if_id_instr: palabra := CERO;    -- if_id_pc = dirección de la instrucción
    signal if_id_valida: std_logic := '0';

    -- ---------- ID ----------
    signal id_control: t_control := CONTROL_NOP;
    signal id_ra, id_rb, id_rd: dir_reg := (others => '0');
    signal id_inm: palabra := CERO;
    signal id_desp: std_logic_vector(7 downto 0) := (others => '0');
    signal id_dato_a, id_dato_b: palabra := CERO;   -- del banco de registros
    signal id_va, id_vb: palabra := CERO;   -- con r15 = PC + 8
    signal id_vb_salto: palabra := CERO;   -- para bx (con adelantamiento)
    signal id_pc_mas8: palabra := CERO;
    signal id_n, id_z, id_c, id_v: std_logic := '0'; -- banderas vistas desde ID
    signal id_cumple, id_tomar: std_logic := '0';
    signal id_es_salto: std_logic := '0';
    signal id_destino: palabra := CERO;
    signal id_desp_salto: std_logic_vector(25 downto 0) := (others => '0');   -- desplazamiento24 << 2
    signal detener: std_logic := '0';

    -- ---------- ID/EX ----------
    signal id_ex_pc, id_ex_va, id_ex_vb, id_ex_inm: palabra := CERO;
    signal id_ex_ra, id_ex_rb, id_ex_rd: dir_reg := (others => '0');
    signal id_ex_desp: std_logic_vector(7 downto 0) := (others => '0');
    signal id_ex_control: t_control := CONTROL_NOP;

    -- ---------- EX ----------
    signal adelantar_a, adelantar_b: std_logic_vector(1 downto 0) := (others => '0');
    signal ex_fwd_a, ex_fwd_b: palabra := CERO;
    signal ex_cant_desp: std_logic_vector(7 downto 0) := (others => '0');
    signal ex_desplazado: palabra := CERO;
    signal ex_carry_desp, ex_c_op2: std_logic := '0';
    signal ex_op_b, ex_alu: palabra := CERO;
    signal ex_n, ex_z, ex_c, ex_v: std_logic := '0';
    signal ex_cumple, ex_fija: std_logic := '0';
    signal ex_resultado: palabra := CERO;
    signal ex_control: t_control := CONTROL_NOP;  -- control ya anulado si la condición falla

    -- ---------- banderas ----------
    signal flag_n, flag_z, flag_c, flag_v: std_logic := '0';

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
    --  IF
    -- =========================================================
    pc_mas4 <= std_logic_vector(unsigned(pc) + 4);

    mem_instr : entity work.memoria_instrucciones
        port map (direccion => pc, instr => instr_if);

    -- =========================================================
    --  ID
    -- =========================================================
    control : entity work.unidad_control
        port map (instr => if_id_instr, valida => if_id_valida, control => id_control,
                  ra => id_ra, rb => id_rb, rd => id_rd, inm => id_inm, desp => id_desp);

    registros : entity work.banco_registros
        generic map (SP_INICIAL => SP_INICIAL)
        port map (clk => clk, reset => reset,
                  ra => id_ra, rb => id_rb, dato_a => id_dato_a, dato_b => id_dato_b,
                  escribir => wb_escribir, rd => mem_wb_rd, dato_escritura => wb_dato,
                  reg_r0 => resultado);

    -- Leer r15 (pc) entrega la dirección de la instrucción + 8
    id_pc_mas8 <= std_logic_vector(unsigned(if_id_pc) + 8);
    id_va <= id_pc_mas8 when id_ra = "1111" else id_dato_a;
    id_vb <= id_pc_mas8 when id_rb = "1111" else id_dato_b;

    riesgos : entity work.unidad_riesgos
        port map (ra => id_ra, rb => id_rb,
                  usa_ra => id_control.usa_ra, usa_rb => id_control.usa_rb,
                  es_salto_reg => id_control.salto_reg,
                  id_ex_mem_read => id_ex_control.mem_read,
                  id_ex_reg_write => id_ex_control.reg_write,
                  id_ex_rd => id_ex_rd,
                  ex_mem_mem_read => ex_mem_control.mem_read,
                  ex_mem_reg_write => ex_mem_control.reg_write,
                  ex_mem_rd => ex_mem_rd,
                  detener => detener);

    -- Valor de Rm para bx (adelantado desde EX/MEM si no es un ldr)
    id_vb_salto <= ex_mem_resultado when (ex_mem_control.reg_write = '1' and ex_mem_control.mem_read = '0' and
                                          ex_mem_rd = id_rb) else id_vb;

    -- Banderas vistas desde ID: si la instrucción en EX las está cambiando, se adelantan
    id_n <= ex_n when ex_fija = '1' else flag_n;
    id_z <= ex_z when ex_fija = '1' else flag_z;
    id_c <= ex_c when ex_fija = '1' else flag_c;
    id_v <= ex_v when ex_fija = '1' else flag_v;

    id_cumple   <= condicion_cumple(id_control.cond, id_n, id_z, id_c, id_v);
    id_es_salto <= id_control.salto or id_control.salto_reg;
    id_tomar    <= '1' when detener = '0' and id_es_salto = '1' and id_cumple = '1' else '0';

    -- Destino: b/bl -> PC + 8 + (desplazamiento24 << 2);  bx -> Rm
    id_desp_salto <= if_id_instr(23 downto 0) & "00";
    id_destino <= id_vb_salto(31 downto 1) & '0' when id_control.salto_reg = '1' else
                  std_logic_vector(signed(id_pc_mas8) + resize(signed(id_desp_salto), 32));

    -- =========================================================
    --  EX
    -- =========================================================
    adelanto : entity work.unidad_adelantamiento
        port map (id_ex_ra => id_ex_ra, id_ex_rb => id_ex_rb,
                  ex_mem_reg_write => ex_mem_control.reg_write, ex_mem_rd => ex_mem_rd,
                  mem_wb_reg_write => mem_wb_control.reg_write, mem_wb_rd => mem_wb_rd,
                  adelantar_a => adelantar_a, adelantar_b => adelantar_b);

    ex_fwd_a <= ex_mem_resultado when adelantar_a = "10" else
                wb_dato          when adelantar_a = "01" else
                id_ex_va;
    ex_fwd_b <= ex_mem_resultado when adelantar_b = "10" else
                wb_dato          when adelantar_b = "01" else
                id_ex_vb;

    -- Barrel shifter sobre el operando B
    ex_cant_desp <= ex_fwd_a(7 downto 0) when id_ex_control.desp_por_reg = '1' else id_ex_desp;

    shifter : entity work.desplazador
        port map (valor => ex_fwd_b, tipo => id_ex_control.desp_tipo, cantidad => ex_cant_desp,
                  por_registro => id_ex_control.desp_por_reg, carry_in => flag_c,
                  resultado => ex_desplazado, carry_out => ex_carry_desp);

    ex_op_b  <= id_ex_inm when id_ex_control.src_b_inm = '1' else ex_desplazado;
    ex_c_op2 <= id_ex_inm(31) when (id_ex_control.src_b_inm = '1' and id_ex_control.inm_rotado = '1') else
                flag_c        when id_ex_control.src_b_inm = '1' else
                ex_carry_desp;

    unidad_alu : entity work.alu
        port map (a => ex_fwd_a, b => ex_op_b, inm => id_ex_inm, operacion => id_ex_control.alu_op,
                  c_in => flag_c, c_desp => ex_c_op2, v_in => flag_v,
                  resultado => ex_alu, n => ex_n, z => ex_z, c => ex_c, v => ex_v);

    -- Ejecución condicional
    ex_cumple <= condicion_cumple(id_ex_control.cond, flag_n, flag_z, flag_c, flag_v);
    ex_fija   <= id_ex_control.fija_banderas and id_ex_control.valida and ex_cumple;

    process (id_ex_control, ex_cumple)
        variable c : t_control;
    begin
        c := id_ex_control;
        if ex_cumple = '0' then                 -- la condición no se cumple: se anula
            c.reg_write := '0';
            c.mem_read  := '0';
            c.mem_write := '0';
            c.mem_to_reg := '0';
        end if;
        ex_control <= c;
    end process;

    ex_resultado <= std_logic_vector(unsigned(id_ex_pc) + 4) when id_ex_control.enlace = '1' else ex_alu;

    -- =========================================================
    --  MEM
    -- =========================================================
    mem_datos : entity work.memoria_datos
        port map (clk => clk, direccion => ex_mem_resultado, dato_entrada => ex_mem_dato,
                  leer => ex_mem_control.mem_read, escribir => ex_mem_control.mem_write,
                  tam => ex_mem_control.tam_mem, dato_salida => mem_dato_leido);

    -- =========================================================
    --  WB
    -- =========================================================
    wb_dato     <= mem_wb_dato_mem when mem_wb_control.mem_to_reg = '1' else mem_wb_resultado;
    wb_escribir <= mem_wb_control.reg_write and not fin;

    -- =========================================================
    --  Registros de segmentación y banderas
    -- =========================================================
    process (clk)
        variable c_id : t_control;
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
                flag_n <= '0'; flag_z <= '0'; flag_c <= '0'; flag_v <= '0';
            elsif fin = '0' then
                -- ----- PC e IF/ID -----
                if detener = '0' then
                    if id_tomar = '1' then
                        pc <= id_destino;
                    elsif fetch_detenido = '0' and id_control.svc = '0' then
                        pc <= pc_mas4;
                    end if;

                    if id_tomar = '1' or id_control.svc = '1' or fetch_detenido = '1' then
                        if_id_instr  <= NOP;                       -- IF.Flush
                        if_id_valida <= '0';
                    else
                        if_id_instr  <= instr_if;
                        if_id_pc     <= pc;
                        if_id_valida <= '1';
                    end if;

                    if id_control.svc = '1' then
                        fetch_detenido <= '1';
                    end if;
                end if;

                -- ----- ID/EX -----
                -- Los saltos ya se resolvieron en ID: pasan con condición "siempre",
                -- y bl solo escribe lr si el salto se tomó.
                c_id := id_control;
                if id_es_salto = '1' then
                    c_id.reg_write := id_control.reg_write and id_cumple;
                    c_id.cond      := COND_SIEMPRE;
                end if;
                id_ex_pc   <= if_id_pc;
                id_ex_va   <= id_va;
                id_ex_vb   <= id_vb;
                id_ex_inm  <= id_inm;
                id_ex_ra   <= id_ra;
                id_ex_rb   <= id_rb;
                id_ex_rd   <= id_rd;
                id_ex_desp <= id_desp;
                if detener = '1' then
                    id_ex_control <= CONTROL_NOP;                  -- burbuja
                else
                    id_ex_control <= c_id;
                end if;

                -- ----- Banderas (se escriben al final de EX) -----
                if ex_fija = '1' then
                    flag_n <= ex_n; flag_z <= ex_z; flag_c <= ex_c; flag_v <= ex_v;
                end if;

                -- ----- EX/MEM -----
                ex_mem_resultado <= ex_resultado;
                ex_mem_dato      <= ex_fwd_b;                      -- str: el dato viene por el puerto B
                ex_mem_rd        <= id_ex_rd;
                ex_mem_control   <= ex_control;

                -- ----- MEM/WB -----
                mem_wb_dato_mem  <= mem_dato_leido;
                mem_wb_resultado <= ex_mem_resultado;
                mem_wb_rd        <= ex_mem_rd;
                mem_wb_control   <= ex_mem_control;

                if mem_wb_control.svc = '1' then
                    fin <= '1';
                end if;
            end if;
        end if;
    end process;

    terminado      <= fin;
    banderas       <= flag_n & flag_z & flag_c & flag_v;
    pc_actual      <= pc;
    instr_retirada <= mem_wb_control.valida and not fin;
end architecture;
