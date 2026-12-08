-- ============================================================
--  Procesador MIPS32 (enteros) segmentado en 5 etapas
--
--     IF  -> búsqueda de la instrucción
--     ID  -> decodificación, lectura de registros, extensión del inmediato,
--            detección de riesgos y RESOLUCIÓN DE SALTOS (comparador '=')
--     EX  -> ALU con unidad de adelantamiento; registros HI/LO (mult, div)
--     MEM -> memoria de datos
--     WB  -> escritura en el banco de registros
--
--  Registros de segmentación: IF/ID, ID/EX, EX/MEM, MEM/WB
--
--  Sin ranuras de retardo (como MARS por defecto): si un salto se toma,
--  la instrucción que estaba en IF se descarta (IF.Flush) -> 1 ciclo perdido.
--
--  Fin del programa: al llegar 'syscall' a ID se deja de buscar instrucciones;
--  cuando llega a WB se activa 'terminado'. 'resultado' = $a0 (exit2 de MARS).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;
use work.programa_pkg.all;

entity procesador_mips is
    port (
        clk, reset      : in  std_logic;
        terminado       : out std_logic;       -- '1' cuando se ejecutó syscall
        resultado       : out palabra;         -- $a0
        reg_v0          : out palabra;         -- $v0 (número de syscall)
        pc_actual       : out palabra;
        instr_retirada  : out std_logic        -- '1' cada ciclo que una instrucción sale de WB
    );
end entity;

architecture segmentado of procesador_mips is
    -- ---------- IF ----------
    signal pc, pc_mas4, instr_if: palabra := CERO;
    signal fetch_detenido, fin: std_logic := '0';

    -- ---------- IF/ID ----------
    signal if_id_pc, if_id_instr: palabra := CERO;    -- if_id_pc guarda PC + 4
    signal if_id_valida: std_logic := '0';

    -- ---------- ID ----------
    signal id_rs, id_rt, id_rd: dir_reg := (others => '0');
    signal id_control: t_control := CONTROL_NOP;
    signal id_imm, id_dato1, id_dato2: palabra := CERO;
    signal id_v1, id_v2: palabra := CERO;
    signal id_condicion, id_tomar: std_logic := '0';
    signal id_destino: palabra := CERO;
    signal id_desp_salto: palabra := CERO;     -- inmediato << 2
    signal id_es_salto, detener: std_logic := '0';

    -- ---------- ID/EX ----------
    signal id_ex_pc, id_ex_dato1, id_ex_dato2, id_ex_imm: palabra := CERO;
    signal id_ex_rs, id_ex_rt, id_ex_rd, id_ex_shamt: dir_reg := (others => '0');
    signal id_ex_control: t_control := CONTROL_NOP;

    -- ---------- EX ----------
    signal adelantar_a, adelantar_b: std_logic_vector(1 downto 0) := (others => '0');
    signal ex_fwd_a, ex_fwd_b: palabra := CERO;     -- valores de rs y rt ya adelantados
    signal ex_op_a, ex_op_b, ex_alu: palabra := CERO;
    signal ex_resultado: palabra := CERO;
    signal hi, lo: palabra := CERO;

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
    id_rs <= if_id_instr(25 downto 21);
    id_rt <= if_id_instr(20 downto 16);

    control : entity work.unidad_control
        port map (instr => if_id_instr, valida => if_id_valida, control => id_control);

    -- Registro destino (RegDst): rt (tipo I), rd (tipo R) o $31 (jal)
    id_rd <= if_id_instr(15 downto 11) when id_control.reg_dst = DST_RD else
             "11111"                   when id_control.reg_dst = DST_RA else
             if_id_instr(20 downto 16);

    extension : entity work.extension_inmediato
        port map (instr => if_id_instr, inmediato => id_imm);

    registros : entity work.banco_registros
        generic map (SP_INICIAL => SP_INICIAL)
        port map (clk => clk, reset => reset,
                  rs1 => id_rs, rs2 => id_rt, dato1 => id_dato1, dato2 => id_dato2,
                  escribir => wb_escribir, rd => mem_wb_rd, dato_escritura => wb_dato,
                  reg_v0 => reg_v0, reg_a0 => resultado);

    id_es_salto <= id_control.salto_cond or id_control.salto_reg;

    riesgos : entity work.unidad_riesgos
        port map (rs1 => id_rs, rs2 => id_rt,
                  usa_rs1 => id_control.usa_rs, usa_rs2 => id_control.usa_rt,
                  es_salto_id => id_es_salto,
                  id_ex_mem_read => id_ex_control.mem_read,
                  id_ex_reg_write => id_ex_control.reg_write,
                  id_ex_rd => id_ex_rd,
                  ex_mem_mem_read => ex_mem_control.mem_read,
                  ex_mem_rd => ex_mem_rd,
                  detener => detener);

    -- Adelantamiento hacia el comparador de ID (desde EX/MEM, si no es una carga)
    id_v1 <= ex_mem_resultado when (ex_mem_control.reg_write = '1' and ex_mem_control.mem_read = '0' and
                                    ex_mem_rd /= "00000" and ex_mem_rd = id_rs) else id_dato1;
    id_v2 <= ex_mem_resultado when (ex_mem_control.reg_write = '1' and ex_mem_control.mem_read = '0' and
                                    ex_mem_rd /= "00000" and ex_mem_rd = id_rt) else id_dato2;

    -- Comparador de saltos ('=' del diagrama, más blez/bgtz/bltz/bgez)
    process (id_control, id_v1, id_v2)
        variable tipo : std_logic_vector(2 downto 0);
        variable c    : boolean;
    begin
        tipo := id_control.tipo_salto;
        case tipo is
            when SALTO_BEQ  => c := id_v1 = id_v2;
            when SALTO_BNE  => c := id_v1 /= id_v2;
            when SALTO_BLEZ => c := signed(id_v1) <= 0;
            when SALTO_BGTZ => c := signed(id_v1) > 0;
            when SALTO_BLTZ => c := signed(id_v1) < 0;
            when others     => c := signed(id_v1) >= 0;
        end case;
        if c then id_condicion <= '1'; else id_condicion <= '0'; end if;
    end process;

    -- Dirección destino:
    --   beq...   : (PC+4) + (inmediato << 2)
    --   j, jal   : (PC+4)[31:28] & destino(26) & "00"
    --   jr, jalr : rs
    id_desp_salto <= id_imm(29 downto 0) & "00";
    id_destino <= id_v1 when id_control.salto_reg = '1' else
                  if_id_pc(31 downto 28) & if_id_instr(25 downto 0) & "00" when id_control.salto = '1' else
                  std_logic_vector(unsigned(if_id_pc) + unsigned(id_desp_salto));

    id_tomar <= '1' when detener = '0' and
                         (id_control.salto = '1' or id_control.salto_reg = '1' or
                          (id_control.salto_cond = '1' and id_condicion = '1'))
                else '0';

    -- =========================================================
    --  EX
    -- =========================================================
    adelanto : entity work.unidad_adelantamiento
        port map (id_ex_rs1 => id_ex_rs, id_ex_rs2 => id_ex_rt,
                  ex_mem_reg_write => ex_mem_control.reg_write, ex_mem_rd => ex_mem_rd,
                  mem_wb_reg_write => mem_wb_control.reg_write, mem_wb_rd => mem_wb_rd,
                  adelantar_a => adelantar_a, adelantar_b => adelantar_b);

    ex_fwd_a <= ex_mem_resultado when adelantar_a = "10" else
                wb_dato          when adelantar_a = "01" else
                id_ex_dato1;
    ex_fwd_b <= ex_mem_resultado when adelantar_b = "10" else
                wb_dato          when adelantar_b = "01" else
                id_ex_dato2;

    ex_op_a <= ex_fwd_b when id_ex_control.alu_src_a = '1' else ex_fwd_a;
    ex_op_b <= id_ex_imm                     when id_ex_control.alu_src_b = SRC_B_INM else
               x"000000" & "000" & id_ex_shamt when id_ex_control.alu_src_b = SRC_B_SHAMT else
               ex_fwd_a                      when id_ex_control.alu_src_b = SRC_B_RS else
               ex_fwd_b;

    unidad_alu : entity work.alu
        port map (a => ex_op_a, b => ex_op_b, operacion => id_ex_control.alu_op, resultado => ex_alu);

    ex_resultado <= id_ex_pc when id_ex_control.enlace = '1' else      -- jal/jalr: PC + 4
                    lo       when id_ex_control.lee_hilo = "01" else   -- mflo
                    hi       when id_ex_control.lee_hilo = "10" else   -- mfhi
                    ex_alu;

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
    --  Registros de segmentación y HI/LO
    -- =========================================================
    process (clk)
        variable prod_s : signed(63 downto 0);
        variable prod_u : unsigned(63 downto 0);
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
                hi <= CERO; lo <= CERO;
            elsif fin = '0' then
                -- ----- PC e IF/ID -----
                if detener = '0' then
                    if id_tomar = '1' then
                        pc <= id_destino;
                    elsif fetch_detenido = '0' and id_control.syscall = '0' then
                        pc <= pc_mas4;
                    end if;

                    if id_tomar = '1' or id_control.syscall = '1' or fetch_detenido = '1' then
                        if_id_instr  <= NOP;                       -- IF.Flush
                        if_id_valida <= '0';
                    else
                        if_id_instr  <= instr_if;
                        if_id_pc     <= pc_mas4;
                        if_id_valida <= '1';
                    end if;

                    if id_control.syscall = '1' then
                        fetch_detenido <= '1';
                    end if;
                end if;

                -- ----- ID/EX -----
                id_ex_pc    <= if_id_pc;
                id_ex_dato1 <= id_dato1;
                id_ex_dato2 <= id_dato2;
                id_ex_imm   <= id_imm;
                id_ex_rs    <= id_rs;
                id_ex_rt    <= id_rt;
                id_ex_rd    <= id_rd;
                id_ex_shamt <= if_id_instr(10 downto 6);
                if detener = '1' then
                    id_ex_control <= CONTROL_NOP;                  -- burbuja
                    id_ex_rd      <= "00000";
                elsif id_control.reg_write = '0' then
                    id_ex_control <= id_control;
                    id_ex_rd      <= "00000";                      -- no escribe: sin dependencias
                else
                    id_ex_control <= id_control;
                end if;

                -- ----- HI/LO (mult, multu, div, divu) -----
                case id_ex_control.op_hilo is
                    when HILO_MULT =>
                        prod_s := signed(ex_fwd_a) * signed(ex_fwd_b);
                        hi <= std_logic_vector(prod_s(63 downto 32));
                        lo <= std_logic_vector(prod_s(31 downto 0));
                    when HILO_MULTU =>
                        prod_u := unsigned(ex_fwd_a) * unsigned(ex_fwd_b);
                        hi <= std_logic_vector(prod_u(63 downto 32));
                        lo <= std_logic_vector(prod_u(31 downto 0));
                    when HILO_DIV =>
                        if ex_fwd_b = CERO then
                            hi <= ex_fwd_a; lo <= (others => '1');
                        elsif ex_fwd_a = x"80000000" and ex_fwd_b = x"FFFFFFFF" then
                            hi <= CERO; lo <= ex_fwd_a;
                        else
                            lo <= std_logic_vector(signed(ex_fwd_a) / signed(ex_fwd_b));    -- cociente
                            hi <= std_logic_vector(signed(ex_fwd_a) rem signed(ex_fwd_b));  -- residuo
                        end if;
                    when HILO_DIVU =>
                        if ex_fwd_b = CERO then
                            hi <= ex_fwd_a; lo <= (others => '1');
                        else
                            lo <= std_logic_vector(unsigned(ex_fwd_a) / unsigned(ex_fwd_b));
                            hi <= std_logic_vector(unsigned(ex_fwd_a) rem unsigned(ex_fwd_b));
                        end if;
                    when others => null;
                end case;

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

                if mem_wb_control.syscall = '1' then
                    fin <= '1';
                end if;
            end if;
        end if;
    end process;

    terminado      <= fin;
    pc_actual      <= pc;
    instr_retirada <= mem_wb_control.valida and not fin;
end architecture;
