-- ============================================================
--  mips_pkg: tipos y constantes comunes del procesador MIPS
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;

package mips_pkg is
    subtype palabra is std_logic_vector(31 downto 0);
    subtype dir_reg is std_logic_vector(4 downto 0);
    subtype op_alu  is std_logic_vector(3 downto 0);

    constant CERO : palabra := (others => '0');
    constant NOP  : palabra := x"00000000";          -- sll $0, $0, 0

    -- Operaciones de la ALU
    constant ALU_ADD    : op_alu := "0000";
    constant ALU_SUB    : op_alu := "0001";
    constant ALU_AND    : op_alu := "0010";
    constant ALU_OR     : op_alu := "0011";
    constant ALU_XOR    : op_alu := "0100";
    constant ALU_NOR    : op_alu := "0101";
    constant ALU_SLT    : op_alu := "0110";
    constant ALU_SLTU   : op_alu := "0111";
    constant ALU_SLL    : op_alu := "1000";          -- A desplazado B posiciones
    constant ALU_SRL    : op_alu := "1001";
    constant ALU_SRA    : op_alu := "1010";
    constant ALU_MUL    : op_alu := "1011";          -- 32 bits bajos del producto
    constant ALU_PASA_B : op_alu := "1100";          -- resultado = B (lui)

    -- Operando B de la ALU
    constant SRC_B_RT    : std_logic_vector(1 downto 0) := "00";
    constant SRC_B_INM   : std_logic_vector(1 downto 0) := "01";
    constant SRC_B_SHAMT : std_logic_vector(1 downto 0) := "10";   -- sll, srl, sra
    constant SRC_B_RS    : std_logic_vector(1 downto 0) := "11";   -- sllv, srlv, srav

    -- Registro destino
    constant DST_RT : std_logic_vector(1 downto 0) := "00";        -- tipo I
    constant DST_RD : std_logic_vector(1 downto 0) := "01";        -- tipo R
    constant DST_RA : std_logic_vector(1 downto 0) := "10";        -- jal ($31)

    -- Tipo de salto condicional (comparador de ID)
    constant SALTO_BEQ  : std_logic_vector(2 downto 0) := "000";
    constant SALTO_BNE  : std_logic_vector(2 downto 0) := "001";
    constant SALTO_BLEZ : std_logic_vector(2 downto 0) := "010";
    constant SALTO_BGTZ : std_logic_vector(2 downto 0) := "011";
    constant SALTO_BLTZ : std_logic_vector(2 downto 0) := "100";
    constant SALTO_BGEZ : std_logic_vector(2 downto 0) := "101";

    -- Operaciones con HI/LO
    constant HILO_NADA  : std_logic_vector(2 downto 0) := "000";
    constant HILO_MULT  : std_logic_vector(2 downto 0) := "001";
    constant HILO_MULTU : std_logic_vector(2 downto 0) := "010";
    constant HILO_DIV   : std_logic_vector(2 downto 0) := "011";
    constant HILO_DIVU  : std_logic_vector(2 downto 0) := "100";

    -- Señales de control que viajan por la segmentación
    type t_control is record
        valida     : std_logic;                       -- '0' = burbuja
        reg_write  : std_logic;                       -- WB: escribir en el banco
        mem_to_reg : std_logic;                       -- WB: dato de memoria (1) o de EX (0)
        mem_read   : std_logic;                       -- MEM
        mem_write  : std_logic;                       -- MEM
        tam_mem    : std_logic_vector(2 downto 0);    -- MEM: 000 b, 001 h, 010 w, 100 bu, 101 hu
        alu_src_a  : std_logic;                       -- EX: '0' rs, '1' rt (desplazamientos)
        alu_src_b  : std_logic_vector(1 downto 0);    -- EX: rt / inmediato / shamt / rs
        alu_op     : op_alu;                          -- EX
        op_hilo    : std_logic_vector(2 downto 0);    -- EX: mult, multu, div, divu
        lee_hilo   : std_logic_vector(1 downto 0);    -- EX: "01" mflo, "10" mfhi
        enlace     : std_logic;                       -- EX: resultado = PC + 4 (jal, jalr)
        reg_dst    : std_logic_vector(1 downto 0);    -- ID: rt / rd / $ra
        salto_cond : std_logic;                       -- ID: beq, bne, blez...
        tipo_salto : std_logic_vector(2 downto 0);
        salto      : std_logic;                       -- ID: j, jal
        salto_reg  : std_logic;                       -- ID: jr, jalr
        usa_rs     : std_logic;
        usa_rt     : std_logic;
        syscall    : std_logic;                       -- fin del programa
    end record;

    constant CONTROL_NOP : t_control := (
        valida => '0', reg_write => '0', mem_to_reg => '0', mem_read => '0', mem_write => '0',
        tam_mem => "010", alu_src_a => '0', alu_src_b => SRC_B_RT, alu_op => ALU_ADD,
        op_hilo => HILO_NADA, lee_hilo => "00", enlace => '0', reg_dst => DST_RT,
        salto_cond => '0', tipo_salto => SALTO_BEQ, salto => '0', salto_reg => '0',
        usa_rs => '0', usa_rt => '0', syscall => '0');
end package;
