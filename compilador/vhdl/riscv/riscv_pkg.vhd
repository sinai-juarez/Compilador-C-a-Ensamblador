-- ============================================================
--  riscv_pkg: tipos y constantes comunes del procesador RISC-V
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;

package riscv_pkg is
    subtype palabra is std_logic_vector(31 downto 0);
    subtype dir_reg is std_logic_vector(4 downto 0);
    subtype op_alu  is std_logic_vector(4 downto 0);

    constant CERO : palabra := (others => '0');
    constant NOP  : palabra := x"00000013";          -- addi x0, x0, 0

    -- Operaciones de la ALU
    constant ALU_ADD    : op_alu := "00000";
    constant ALU_SUB    : op_alu := "00001";
    constant ALU_SLL    : op_alu := "00010";
    constant ALU_SLT    : op_alu := "00011";
    constant ALU_SLTU   : op_alu := "00100";
    constant ALU_XOR    : op_alu := "00101";
    constant ALU_SRL    : op_alu := "00110";
    constant ALU_SRA    : op_alu := "00111";
    constant ALU_OR     : op_alu := "01000";
    constant ALU_AND    : op_alu := "01001";
    constant ALU_MUL    : op_alu := "01010";
    constant ALU_MULH   : op_alu := "01011";
    constant ALU_MULHSU : op_alu := "01100";
    constant ALU_MULHU  : op_alu := "01101";
    constant ALU_DIV    : op_alu := "01110";
    constant ALU_DIVU   : op_alu := "01111";
    constant ALU_REM    : op_alu := "10000";
    constant ALU_REMU   : op_alu := "10001";
    constant ALU_PASA_B : op_alu := "10010";          -- resultado = B (lui)

    -- Fuente del operando A de la ALU
    constant SRC_A_RS1  : std_logic_vector(1 downto 0) := "00";
    constant SRC_A_PC   : std_logic_vector(1 downto 0) := "01";   -- auipc
    constant SRC_A_CERO : std_logic_vector(1 downto 0) := "10";

    -- Señales de control que viajan por la segmentación
    type t_control is record
        valida     : std_logic;                       -- '0' = burbuja
        reg_write  : std_logic;                       -- WB: escribir en el banco
        mem_to_reg : std_logic;                       -- WB: dato de memoria (1) o de la ALU (0)
        mem_read   : std_logic;                       -- MEM: leer memoria
        mem_write  : std_logic;                       -- MEM: escribir memoria
        tam_mem    : std_logic_vector(2 downto 0);    -- MEM: funct3 (lb, lh, lw, lbu, lhu / sb, sh, sw)
        alu_src_a  : std_logic_vector(1 downto 0);    -- EX: rs1 / PC / 0
        alu_src_b  : std_logic;                       -- EX: rs2 (0) o inmediato (1)
        alu_op     : op_alu;                          -- EX: operación
        enlace     : std_logic;                       -- EX: resultado = PC + 4 (jal, jalr)
        salto_cond : std_logic;                       -- ID: beq, bne, blt...
        salto      : std_logic;                       -- ID: jal
        salto_reg  : std_logic;                       -- ID: jalr
        usa_rs1    : std_logic;
        usa_rs2    : std_logic;
        ecall      : std_logic;                       -- fin del programa
    end record;

    constant CONTROL_NOP : t_control := (
        valida => '0', reg_write => '0', mem_to_reg => '0', mem_read => '0', mem_write => '0',
        tam_mem => "000", alu_src_a => SRC_A_RS1, alu_src_b => '0', alu_op => ALU_ADD,
        enlace => '0', salto_cond => '0', salto => '0', salto_reg => '0',
        usa_rs1 => '0', usa_rs2 => '0', ecall => '0');
end package;
