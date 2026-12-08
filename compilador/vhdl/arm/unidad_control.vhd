-- ============================================================
--  Unidad de control ARM (decodificador).
--  Además de las señales de control produce:
--    ra, rb : registros que se leen (puerto A y puerto B)
--    rd     : registro destino
--    inm    : inmediato ya extendido (rotado, imm12, imm8, imm16)
--    desp   : cantidad de desplazamiento inmediata (imm5)
--
--  Uso de los puertos de lectura según la clase de instrucción:
--    procesamiento de datos   A = Rn          B = Rm
--    mov/mvn Rm, <desp> Rs    A = Rs          B = Rm
--    mul Rd, Rm, Rs           A = Rs          B = Rm
--    ldr Rd, [Rn, ...]        A = Rn          B = Rm (si el desplazamiento es registro)
--    str Rd, [Rn, #n]         A = Rn          B = Rd (dato a guardar)
--    movt / sxtb / bx         B = Rd / Rm / Rm
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity unidad_control is
    port (
        instr   : in  palabra;
        valida  : in  std_logic;
        control : out t_control;
        ra, rb  : out dir_reg := (others => '0');
        rd      : out dir_reg := (others => '0');
        inm     : out palabra := (others => '0');
        desp    : out std_logic_vector(7 downto 0) := (others => '0')
    );
end entity;

architecture comportamiento of unidad_control is
begin
    process (instr, valida)
        variable c      : t_control;
        variable opcode : std_logic_vector(3 downto 0);
        variable rot    : natural range 0 to 30;
        variable imm8   : unsigned(31 downto 0);
        variable i_bit, s_bit, l_bit, u_bit : std_logic;
        variable v_ra, v_rb, v_rd : dir_reg;
        variable v_inm  : palabra;
        variable clase  : std_logic_vector(2 downto 0);
        variable sh     : std_logic_vector(1 downto 0);
        variable v_desp : std_logic_vector(7 downto 0);
    begin
        c := CONTROL_NOP;
        c.valida := '1';
        c.cond   := instr(31 downto 28);
        opcode   := instr(24 downto 21);
        i_bit    := instr(25);
        s_bit    := instr(20);
        l_bit    := instr(20);
        u_bit    := instr(23);
        clase    := instr(27 downto 25);
        v_ra     := instr(19 downto 16);       -- Rn
        v_rb     := instr(3 downto 0);         -- Rm
        v_rd     := instr(15 downto 12);       -- Rd
        v_inm    := CERO;
        sh       := instr(6 downto 5);
        c.desp_tipo := sh;
        v_desp   := "000" & instr(11 downto 7);   -- imm5 (solo en procesamiento de datos y ldr/str)

        if instr(27 downto 24) = "1111" then                                -- svc
            c.svc := '1';
        elsif clase = "101" then                                            -- b / bl
            c.salto := '1';
            if instr(24) = '1' then
                c.reg_write := '1'; c.enlace := '1'; v_rd := "1110";       -- lr
            end if;
        elsif instr(27 downto 4) = x"12FFF1" then                           -- bx Rm
            c.salto_reg := '1'; c.usa_rb := '1';
        elsif instr(27 downto 20) = "00110000" or instr(27 downto 20) = "00110100" then   -- movw / movt
            v_inm := x"0000" & instr(19 downto 16) & instr(11 downto 0);
            c.reg_write := '1'; c.src_b_inm := '1';
            c.desp_tipo := "00"; v_desp := (others => '0');
            if instr(22) = '1' then                                         -- movt: B = Rd actual
                c.alu_op := ALU_MOVT; c.src_b_inm := '0'; c.usa_rb := '1';
                v_rb := instr(15 downto 12);
            else
                c.alu_op := ALU_MOV;
            end if;
        elsif instr(27 downto 16) = x"6AF" and instr(11 downto 4) = x"07" then   -- sxtb
            c.reg_write := '1'; c.usa_rb := '1'; c.alu_op := ALU_SXTB;
            c.desp_tipo := "00"; v_desp := (others => '0');
        elsif instr(27 downto 22) = "000000" and instr(7 downto 4) = "1001" then  -- mul
            c.reg_write := '1'; c.alu_op := ALU_MUL; c.fija_banderas := s_bit;
            c.usa_ra := '1'; c.usa_rb := '1';
            c.desp_tipo := "00"; v_desp := (others => '0');                -- B = Rm sin desplazar
            v_ra := instr(11 downto 8);                                     -- Rs
            v_rd := instr(19 downto 16);
        elsif clase = "000" and instr(7) = '1' and instr(4) = '1' then      -- ldrsb, ldrh, ldrsh, strh
            c.usa_ra := '1';
            c.desp_tipo := "00"; v_desp := (others => '0');                -- B = Rm sin desplazar
            if u_bit = '1' then c.alu_op := ALU_ADD; else c.alu_op := ALU_SUB; end if;
            if instr(22) = '1' then                                         -- inmediato de 8 bits
                c.src_b_inm := '1';
                v_inm := x"000000" & instr(11 downto 8) & instr(3 downto 0);
            else
                c.usa_rb := '1';                                            -- registro Rm
            end if;
            if l_bit = '1' then
                c.reg_write := '1'; c.mem_read := '1'; c.mem_to_reg := '1';
                case sh is
                    when "10"   => c.tam_mem := "000";                      -- ldrsb
                    when "11"   => c.tam_mem := "001";                      -- ldrsh
                    when others => c.tam_mem := "101";                      -- ldrh
                end case;
            else
                c.mem_write := '1'; c.tam_mem := "001";                     -- strh
                c.usa_rb := '1'; v_rb := instr(15 downto 12);
            end if;
        elsif instr(27 downto 26) = "01" then                               -- ldr, str, ldrb, strb
            c.usa_ra := '1';
            if u_bit = '1' then c.alu_op := ALU_ADD; else c.alu_op := ALU_SUB; end if;
            if i_bit = '0' then
                c.src_b_inm := '1';
                v_inm := x"00000" & instr(11 downto 0);
            else
                c.usa_rb := '1';                                            -- Rm desplazado por imm5
            end if;
            if l_bit = '1' then
                c.reg_write := '1'; c.mem_read := '1'; c.mem_to_reg := '1';
                if instr(22) = '1' then c.tam_mem := "100"; else c.tam_mem := "010"; end if;
            else
                c.mem_write := '1';
                if instr(22) = '1' then c.tam_mem := "000"; else c.tam_mem := "010"; end if;
                c.usa_rb := '1'; v_rb := instr(15 downto 12);               -- dato a guardar
            end if;
        elsif instr(27 downto 26) = "00" then                               -- procesamiento de datos
            c.alu_op := '0' & opcode;
            c.fija_banderas := s_bit;
            if opcode(3 downto 2) = "10" then
                c.reg_write := '0';                                         -- tst, teq, cmp, cmn
            else
                c.reg_write := '1';
            end if;
            if opcode = "1101" or opcode = "1111" then
                c.usa_ra := '0';                                            -- mov, mvn: no usan Rn
            else
                c.usa_ra := '1';
            end if;
            if i_bit = '1' then                                             -- inmediato rotado
                rot := 2 * to_integer(unsigned(instr(11 downto 8)));
                imm8 := resize(unsigned(instr(7 downto 0)), 32);
                v_inm := std_logic_vector(rotate_right(imm8, rot));
                c.src_b_inm := '1';
                if rot /= 0 then c.inm_rotado := '1'; end if;
            else
                c.usa_rb := '1';
                if instr(4) = '1' then                                      -- desplazamiento por registro Rs
                    c.desp_por_reg := '1';
                    c.usa_ra := '1';
                    v_ra := instr(11 downto 8);
                end if;
            end if;
        else
            c.valida := '1';                                                -- no soportada: se ignora
        end if;

        if valida = '0' then
            c := CONTROL_NOP;
        end if;
        control <= c;
        ra <= v_ra;
        rb <= v_rb;
        rd <= v_rd;
        inm <= v_inm;
        desp <= v_desp;
    end process;
end architecture;
