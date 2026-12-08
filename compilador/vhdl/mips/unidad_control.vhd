-- ============================================================
--  Unidad de control MIPS: decodifica opcode (y funct en tipo R)
--  y genera las señales de control de todas las etapas.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

entity unidad_control is
    port (
        instr   : in  palabra;
        valida  : in  std_logic;            -- '0' si es una burbuja
        control : out t_control
    );
end entity;

architecture comportamiento of unidad_control is
begin
    process (instr, valida)
        variable c      : t_control;
        variable opcode : std_logic_vector(5 downto 0);
        variable funct  : std_logic_vector(5 downto 0);
        variable rt     : std_logic_vector(4 downto 0);
    begin
        opcode := instr(31 downto 26);
        funct  := instr(5 downto 0);
        rt     := instr(20 downto 16);
        c := CONTROL_NOP;
        c.valida := '1';

        case opcode is
            when "000000" =>                                        -- tipo R
                c.reg_write := '1'; c.reg_dst := DST_RD;
                c.usa_rs := '1'; c.usa_rt := '1';
                case funct is
                    when "100000" | "100001" => c.alu_op := ALU_ADD;           -- add, addu
                    when "100010" | "100011" => c.alu_op := ALU_SUB;           -- sub, subu
                    when "100100" => c.alu_op := ALU_AND;
                    when "100101" => c.alu_op := ALU_OR;
                    when "100110" => c.alu_op := ALU_XOR;
                    when "100111" => c.alu_op := ALU_NOR;
                    when "101010" => c.alu_op := ALU_SLT;
                    when "101011" => c.alu_op := ALU_SLTU;
                    when "000000" | "000010" | "000011" =>                      -- sll, srl, sra
                        c.usa_rs := '0'; c.alu_src_a := '1'; c.alu_src_b := SRC_B_SHAMT;
                        if funct = "000000" then c.alu_op := ALU_SLL;
                        elsif funct = "000010" then c.alu_op := ALU_SRL;
                        else c.alu_op := ALU_SRA; end if;
                    when "000100" | "000110" | "000111" =>                      -- sllv, srlv, srav
                        c.alu_src_a := '1'; c.alu_src_b := SRC_B_RS;
                        if funct = "000100" then c.alu_op := ALU_SLL;
                        elsif funct = "000110" then c.alu_op := ALU_SRL;
                        else c.alu_op := ALU_SRA; end if;
                    when "001000" =>                                            -- jr
                        c.reg_write := '0'; c.usa_rt := '0'; c.salto_reg := '1';
                    when "001001" =>                                            -- jalr
                        c.usa_rt := '0'; c.salto_reg := '1'; c.enlace := '1';
                    when "001100" =>                                            -- syscall
                        c.reg_write := '0'; c.usa_rs := '0'; c.usa_rt := '0'; c.syscall := '1';
                    when "010000" =>                                            -- mfhi
                        c.usa_rs := '0'; c.usa_rt := '0'; c.lee_hilo := "10";
                    when "010010" =>                                            -- mflo
                        c.usa_rs := '0'; c.usa_rt := '0'; c.lee_hilo := "01";
                    when "011000" => c.reg_write := '0'; c.op_hilo := HILO_MULT;
                    when "011001" => c.reg_write := '0'; c.op_hilo := HILO_MULTU;
                    when "011010" => c.reg_write := '0'; c.op_hilo := HILO_DIV;
                    when "011011" => c.reg_write := '0'; c.op_hilo := HILO_DIVU;
                    when others   => c.reg_write := '0';
                end case;
            when "011100" =>                                        -- mul (SPECIAL2)
                c.reg_write := '1'; c.reg_dst := DST_RD; c.usa_rs := '1'; c.usa_rt := '1';
                c.alu_op := ALU_MUL;
            when "001000" | "001001" =>                             -- addi, addiu
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_ADD;
            when "001010" =>                                        -- slti
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_SLT;
            when "001011" =>                                        -- sltiu
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_SLTU;
            when "001100" =>                                        -- andi
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_AND;
            when "001101" =>                                        -- ori
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_OR;
            when "001110" =>                                        -- xori
                c.reg_write := '1'; c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_XOR;
            when "001111" =>                                        -- lui
                c.reg_write := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_PASA_B;
            when "100000" | "100001" | "100011" | "100100" | "100101" =>   -- lb, lh, lw, lbu, lhu
                c.reg_write := '1'; c.mem_read := '1'; c.mem_to_reg := '1';
                c.usa_rs := '1'; c.alu_src_b := SRC_B_INM; c.alu_op := ALU_ADD;
                case opcode is
                    when "100000" => c.tam_mem := "000";
                    when "100001" => c.tam_mem := "001";
                    when "100100" => c.tam_mem := "100";
                    when "100101" => c.tam_mem := "101";
                    when others   => c.tam_mem := "010";
                end case;
            when "101000" | "101001" | "101011" =>                  -- sb, sh, sw
                c.mem_write := '1'; c.usa_rs := '1'; c.usa_rt := '1';
                c.alu_src_b := SRC_B_INM; c.alu_op := ALU_ADD;
                case opcode is
                    when "101000" => c.tam_mem := "000";
                    when "101001" => c.tam_mem := "001";
                    when others   => c.tam_mem := "010";
                end case;
            when "000100" =>                                        -- beq
                c.salto_cond := '1'; c.tipo_salto := SALTO_BEQ; c.usa_rs := '1'; c.usa_rt := '1';
            when "000101" =>                                        -- bne
                c.salto_cond := '1'; c.tipo_salto := SALTO_BNE; c.usa_rs := '1'; c.usa_rt := '1';
            when "000110" =>                                        -- blez
                c.salto_cond := '1'; c.tipo_salto := SALTO_BLEZ; c.usa_rs := '1';
            when "000111" =>                                        -- bgtz
                c.salto_cond := '1'; c.tipo_salto := SALTO_BGTZ; c.usa_rs := '1';
            when "000001" =>                                        -- bltz / bgez
                c.salto_cond := '1'; c.usa_rs := '1';
                if rt(0) = '0' then c.tipo_salto := SALTO_BLTZ; else c.tipo_salto := SALTO_BGEZ; end if;
            when "000010" =>                                        -- j
                c.salto := '1';
            when "000011" =>                                        -- jal
                c.salto := '1'; c.reg_write := '1'; c.enlace := '1'; c.reg_dst := DST_RA;
            when others =>
                null;                                               -- instrucción no soportada = nop
        end case;

        if valida = '0' then
            c := CONTROL_NOP;
        end if;
        control <= c;
    end process;
end architecture;
