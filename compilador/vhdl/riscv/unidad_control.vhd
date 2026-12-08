-- ============================================================
--  Unidad de control: decodifica la instrucción (opcode, funct3, funct7)
--  y genera las señales de control de todas las etapas.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.riscv_pkg.all;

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
        variable funct3 : std_logic_vector(2 downto 0);
        variable funct7 : std_logic_vector(6 downto 0);
        variable op     : op_alu;
        variable opcode : std_logic_vector(6 downto 0);
    begin
        opcode := instr(6 downto 0);
        funct3 := instr(14 downto 12);
        funct7 := instr(31 downto 25);
        c := CONTROL_NOP;
        c.valida := '1';
        c.tam_mem := funct3;

        -- Operación de ALU para tipo R e I aritmético
        case funct3 is
            when "000"  => op := ALU_ADD;
            when "001"  => op := ALU_SLL;
            when "010"  => op := ALU_SLT;
            when "011"  => op := ALU_SLTU;
            when "100"  => op := ALU_XOR;
            when "101"  => if funct7(5) = '1' then op := ALU_SRA; else op := ALU_SRL; end if;
            when "110"  => op := ALU_OR;
            when others => op := ALU_AND;
        end case;

        case opcode is
            when "0110011" =>                                   -- tipo R
                c.reg_write := '1'; c.usa_rs1 := '1'; c.usa_rs2 := '1';
                if funct7 = "0000001" then                      -- extensión M
                    case funct3 is
                        when "000"  => c.alu_op := ALU_MUL;
                        when "001"  => c.alu_op := ALU_MULH;
                        when "010"  => c.alu_op := ALU_MULHSU;
                        when "011"  => c.alu_op := ALU_MULHU;
                        when "100"  => c.alu_op := ALU_DIV;
                        when "101"  => c.alu_op := ALU_DIVU;
                        when "110"  => c.alu_op := ALU_REM;
                        when others => c.alu_op := ALU_REMU;
                    end case;
                elsif funct3 = "000" and funct7(5) = '1' then
                    c.alu_op := ALU_SUB;
                else
                    c.alu_op := op;
                end if;
            when "0010011" =>                                   -- tipo I aritmético
                c.reg_write := '1'; c.usa_rs1 := '1'; c.alu_src_b := '1';
                c.alu_op := op;
                if funct3 = "101" and funct7(5) = '1' then c.alu_op := ALU_SRA; end if;
                if funct3 = "101" and funct7(5) = '0' then c.alu_op := ALU_SRL; end if;
            when "0000011" =>                                   -- cargas
                c.reg_write := '1'; c.mem_read := '1'; c.mem_to_reg := '1';
                c.usa_rs1 := '1'; c.alu_src_b := '1'; c.alu_op := ALU_ADD;
            when "0100011" =>                                   -- almacenamientos
                c.mem_write := '1'; c.usa_rs1 := '1'; c.usa_rs2 := '1';
                c.alu_src_b := '1'; c.alu_op := ALU_ADD;
            when "1100011" =>                                   -- saltos condicionales
                c.salto_cond := '1'; c.usa_rs1 := '1'; c.usa_rs2 := '1';
            when "1101111" =>                                   -- jal
                c.salto := '1'; c.reg_write := '1'; c.enlace := '1';
            when "1100111" =>                                   -- jalr
                c.salto_reg := '1'; c.reg_write := '1'; c.enlace := '1'; c.usa_rs1 := '1';
            when "0110111" =>                                   -- lui
                c.reg_write := '1'; c.alu_src_b := '1'; c.alu_op := ALU_PASA_B;
            when "0010111" =>                                   -- auipc
                c.reg_write := '1'; c.alu_src_a := SRC_A_PC; c.alu_src_b := '1'; c.alu_op := ALU_ADD;
            when "1110011" =>                                   -- ecall
                c.ecall := '1';
            when others =>
                c := CONTROL_NOP;
                c.valida := '1';
        end case;

        if valida = '0' then
            c := CONTROL_NOP;
        end if;
        control <= c;
    end process;
end architecture;
