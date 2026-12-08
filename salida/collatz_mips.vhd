-- ############################################################
--  Procesador MIPS segmentado + programa compilado
--  Archivo generado por el compilador C -> MIPS -> VHDL
--  Simular:  ghdl -a --std=08 <archivo>.vhd
--            ghdl -e --std=08 tb_procesador_mips
--            ghdl -r --std=08 tb_procesador_mips
-- ############################################################

-- ==================== mips_pkg.vhd ====================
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

-- ==================== programa_pkg.vhd ====================
-- ============================================================
--  programa_pkg: PROGRAMA COMPILADO (generado automáticamente)
--  ROM de instrucciones: 108 palabras
--  RAM de datos: 64 KB, datos iniciales: 1028 bytes en 0x10010000
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

package programa_pkg is
    constant NUM_INSTRUCCIONES : natural := 108;
    constant BASE_TEXTO        : palabra := x"00400000";   -- dirección de la 1ª instrucción
    constant DIR_ENTRADA       : palabra := x"00400000";   -- _start
    constant SP_INICIAL        : palabra := x"10020000";   -- pila: final de la RAM
    constant PALABRAS_RAM      : natural := 16384;

    type t_rom is array (0 to NUM_INSTRUCCIONES - 1) of palabra;
    type t_ram is array (0 to PALABRAS_RAM - 1) of palabra;

    constant PROGRAMA : t_rom := (
        -- _start:
            0 => x"0C10003C",   -- 0x00400000: jal main
            1 => x"00402021",   -- 0x00400004: move $a0, $v0
            2 => x"24020011",   -- 0x00400008: li $v0, 17
            3 => x"0000000C",   -- 0x0040000c: syscall
        -- pasos_collatz:
            4 => x"27BDFFF8",   -- 0x00400010: addiu $sp, $sp, -8
            5 => x"AFBF0004",   -- 0x00400014: sw $ra, 4($sp)
            6 => x"AFBE0000",   -- 0x00400018: sw $fp, 0($sp)
            7 => x"27BE0008",   -- 0x0040001c: addiu $fp, $sp, 8
            8 => x"27BDFFD8",   -- 0x00400020: addiu $sp, $sp, -40
            9 => x"AFC4FFF4",   -- 0x00400024: sw $a0, -12($fp)
           10 => x"24080000",   -- 0x00400028: li $t0, 0
           11 => x"AFC8FFF0",   -- 0x0040002c: sw $t0, -16($fp)
        -- _L1:
           12 => x"8FC9FFF4",   -- 0x00400030: lw $t1, -12($fp)
           13 => x"240A0001",   -- 0x00400034: li $t2, 1
           14 => x"012A4023",   -- 0x00400038: subu $t0, $t1, $t2
           15 => x"0008402B",   -- 0x0040003c: sltu $t0, $zero, $t0
           16 => x"AFC8FFEC",   -- 0x00400040: sw $t0, -20($fp)
           17 => x"8FC8FFEC",   -- 0x00400044: lw $t0, -20($fp)
           18 => x"11000023",   -- 0x00400048: beq $t0, $zero, _L2
           19 => x"8FC9FFF4",   -- 0x0040004c: lw $t1, -12($fp)
           20 => x"240A0002",   -- 0x00400050: li $t2, 2
           21 => x"012A001A",   -- 0x00400054: div $t1, $t2
           22 => x"00004010",   -- 0x00400058: mfhi $t0
           23 => x"AFC8FFE8",   -- 0x0040005c: sw $t0, -24($fp)
           24 => x"8FC9FFE8",   -- 0x00400060: lw $t1, -24($fp)
           25 => x"240A0000",   -- 0x00400064: li $t2, 0
           26 => x"012A4023",   -- 0x00400068: subu $t0, $t1, $t2
           27 => x"2D080001",   -- 0x0040006c: sltiu $t0, $t0, 1
           28 => x"AFC8FFE4",   -- 0x00400070: sw $t0, -28($fp)
           29 => x"8FC8FFE4",   -- 0x00400074: lw $t0, -28($fp)
           30 => x"11000008",   -- 0x00400078: beq $t0, $zero, _L3
           31 => x"8FC9FFF4",   -- 0x0040007c: lw $t1, -12($fp)
           32 => x"240A0002",   -- 0x00400080: li $t2, 2
           33 => x"012A001A",   -- 0x00400084: div $t1, $t2
           34 => x"00004012",   -- 0x00400088: mflo $t0
           35 => x"AFC8FFE0",   -- 0x0040008c: sw $t0, -32($fp)
           36 => x"8FC8FFE0",   -- 0x00400090: lw $t0, -32($fp)
           37 => x"AFC8FFF4",   -- 0x00400094: sw $t0, -12($fp)
           38 => x"08100030",   -- 0x00400098: j _L4
        -- _L3:
           39 => x"24090003",   -- 0x0040009c: li $t1, 3
           40 => x"8FCAFFF4",   -- 0x004000a0: lw $t2, -12($fp)
           41 => x"712A4002",   -- 0x004000a4: mul $t0, $t1, $t2
           42 => x"AFC8FFDC",   -- 0x004000a8: sw $t0, -36($fp)
           43 => x"8FC9FFDC",   -- 0x004000ac: lw $t1, -36($fp)
           44 => x"25280001",   -- 0x004000b0: addiu $t0, $t1, 1
           45 => x"AFC8FFD8",   -- 0x004000b4: sw $t0, -40($fp)
           46 => x"8FC8FFD8",   -- 0x004000b8: lw $t0, -40($fp)
           47 => x"AFC8FFF4",   -- 0x004000bc: sw $t0, -12($fp)
        -- _L4:
           48 => x"8FC9FFF0",   -- 0x004000c0: lw $t1, -16($fp)
           49 => x"25280001",   -- 0x004000c4: addiu $t0, $t1, 1
           50 => x"AFC8FFD4",   -- 0x004000c8: sw $t0, -44($fp)
           51 => x"8FC8FFD4",   -- 0x004000cc: lw $t0, -44($fp)
           52 => x"AFC8FFF0",   -- 0x004000d0: sw $t0, -16($fp)
           53 => x"0810000C",   -- 0x004000d4: j _L1
        -- _L2:
           54 => x"8FC2FFF0",   -- 0x004000d8: lw $v0, -16($fp)
        -- _fin_pasos_collatz:
           55 => x"27DDFFF8",   -- 0x004000dc: addiu $sp, $fp, -8
           56 => x"8FBF0004",   -- 0x004000e0: lw $ra, 4($sp)
           57 => x"8FBE0000",   -- 0x004000e4: lw $fp, 0($sp)
           58 => x"27BD0008",   -- 0x004000e8: addiu $sp, $sp, 8
           59 => x"03E00008",   -- 0x004000ec: jr $ra
        -- main:
           60 => x"27BDFFF8",   -- 0x004000f0: addiu $sp, $sp, -8
           61 => x"AFBF0004",   -- 0x004000f4: sw $ra, 4($sp)
           62 => x"AFBE0000",   -- 0x004000f8: sw $fp, 0($sp)
           63 => x"27BE0008",   -- 0x004000fc: addiu $fp, $sp, 8
           64 => x"27BDFFD8",   -- 0x00400100: addiu $sp, $sp, -40
           65 => x"2408001B",   -- 0x00400104: li $t0, 27
           66 => x"AFC8FFF4",   -- 0x00400108: sw $t0, -12($fp)
           67 => x"8FC4FFF4",   -- 0x0040010c: lw $a0, -12($fp)
           68 => x"0C100004",   -- 0x00400110: jal pasos_collatz
           69 => x"AFC2FFEC",   -- 0x00400114: sw $v0, -20($fp)
           70 => x"8FC8FFEC",   -- 0x00400118: lw $t0, -20($fp)
           71 => x"AFC8FFF0",   -- 0x0040011c: sw $t0, -16($fp)
           72 => x"3C081001",   -- 0x00400120: la $t0, __salida
           73 => x"35080000",   -- 0x00400124: la $t0, __salida  (cont.)
           74 => x"AFC8FFE8",   -- 0x00400128: sw $t0, -24($fp)
           75 => x"3C191001",   -- 0x0040012c: la $t9, __n_salida
           76 => x"37390400",   -- 0x00400130: la $t9, __n_salida  (cont.)
           77 => x"8F280000",   -- 0x00400134: lw $t0, 0($t9)
           78 => x"AFC8FFE4",   -- 0x00400138: sw $t0, -28($fp)
           79 => x"3C191001",   -- 0x0040013c: la $t9, __n_salida
           80 => x"37390400",   -- 0x00400140: la $t9, __n_salida  (cont.)
           81 => x"8F290000",   -- 0x00400144: lw $t1, 0($t9)
           82 => x"25280001",   -- 0x00400148: addiu $t0, $t1, 1
           83 => x"AFC8FFE0",   -- 0x0040014c: sw $t0, -32($fp)
           84 => x"8FC8FFE0",   -- 0x00400150: lw $t0, -32($fp)
           85 => x"3C191001",   -- 0x00400154: la $t9, __n_salida
           86 => x"37390400",   -- 0x00400158: la $t9, __n_salida  (cont.)
           87 => x"AF280000",   -- 0x0040015c: sw $t0, 0($t9)
           88 => x"8FC9FFE4",   -- 0x00400160: lw $t1, -28($fp)
           89 => x"312800FF",   -- 0x00400164: andi $t0, $t1, 255
           90 => x"AFC8FFDC",   -- 0x00400168: sw $t0, -36($fp)
           91 => x"8FC9FFDC",   -- 0x0040016c: lw $t1, -36($fp)
           92 => x"240A0004",   -- 0x00400170: li $t2, 4
           93 => x"712A4002",   -- 0x00400174: mul $t0, $t1, $t2
           94 => x"AFC8FFD8",   -- 0x00400178: sw $t0, -40($fp)
           95 => x"8FC9FFE8",   -- 0x0040017c: lw $t1, -24($fp)
           96 => x"8FCAFFD8",   -- 0x00400180: lw $t2, -40($fp)
           97 => x"012A4021",   -- 0x00400184: addu $t0, $t1, $t2
           98 => x"AFC8FFD4",   -- 0x00400188: sw $t0, -44($fp)
           99 => x"8FC9FFD4",   -- 0x0040018c: lw $t1, -44($fp)
          100 => x"8FCAFFF0",   -- 0x00400190: lw $t2, -16($fp)
          101 => x"AD2A0000",   -- 0x00400194: sw $t2, 0($t1)
          102 => x"8FC2FFF0",   -- 0x00400198: lw $v0, -16($fp)
        -- _fin_main:
          103 => x"27DDFFF8",   -- 0x0040019c: addiu $sp, $fp, -8
          104 => x"8FBF0004",   -- 0x004001a0: lw $ra, 4($sp)
          105 => x"8FBE0000",   -- 0x004001a4: lw $fp, 0($sp)
          106 => x"27BD0008",   -- 0x004001a8: addiu $sp, $sp, 8
          107 => x"03E00008"    -- 0x004001ac: jr $ra
    );

    constant DATOS_INICIALES : t_ram := (
            0 => x"00000000",   -- __salida
          256 => x"00000000",   -- __n_salida
        others => (others => '0')
    );
end package;

-- ==================== alu.vhd ====================
-- ============================================================
--  ALU MIPS. Para los desplazamientos, A es el valor a desplazar (rt)
--  y B la cantidad (shamt o rs).
--  mult/div no pasan por aquí: escriben los registros HI/LO (ver procesador_mips).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity alu is
    port (
        a, b      : in  palabra;
        operacion : in  op_alu;
        resultado : out palabra
    );
end entity;

architecture comportamiento of alu is
begin
    process (a, b, operacion)
        variable desp : natural range 0 to 31;
        variable prod : signed(63 downto 0);
        variable r    : palabra;
    begin
        desp := to_integer(unsigned(b(4 downto 0)));
        r := CERO;
        case operacion is
            when ALU_ADD  => r := std_logic_vector(signed(a) + signed(b));
            when ALU_SUB  => r := std_logic_vector(signed(a) - signed(b));
            when ALU_AND  => r := a and b;
            when ALU_OR   => r := a or b;
            when ALU_XOR  => r := a xor b;
            when ALU_NOR  => r := a nor b;
            when ALU_SLT  =>
                if signed(a) < signed(b) then r := x"00000001"; end if;
            when ALU_SLTU =>
                if unsigned(a) < unsigned(b) then r := x"00000001"; end if;
            when ALU_SLL  => r := std_logic_vector(shift_left(unsigned(a), desp));
            when ALU_SRL  => r := std_logic_vector(shift_right(unsigned(a), desp));
            when ALU_SRA  => r := std_logic_vector(shift_right(signed(a), desp));
            when ALU_MUL  =>
                prod := signed(a) * signed(b);
                r := std_logic_vector(prod(31 downto 0));
            when ALU_PASA_B => r := b;
            when others => r := CERO;
        end case;
        resultado <= r;
    end process;
end architecture;

-- ==================== banco_registros.vhd ====================
-- ============================================================
--  Banco de registros MIPS: 32 x 32 bits, $0 siempre vale 0.
--  Escritura en el flanco de subida (WB) y lectura con bypass
--  (si WB escribe el registro que ID lee, se entrega el valor nuevo).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        rs1, rs2      : in  dir_reg;            -- rs, rt
        dato1, dato2  : out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_v0        : out palabra;            -- $2
        reg_a0        : out palabra             -- $4 (código de salida con syscall 17)
    );
end entity;

architecture comportamiento of banco_registros is
    type t_registros is array (0 to 31) of palabra;
    signal regs : t_registros := (others => CERO);
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                regs <= (others => CERO);
                regs(29) <= SP_INICIAL;                         -- $sp
            elsif escribir = '1' and rd /= "00000" then
                regs(to_integer(unsigned(rd))) <= dato_escritura;
            end if;
        end if;
    end process;

    dato1 <= CERO when rs1 = "00000" else
             dato_escritura when (escribir = '1' and rd = rs1) else
             regs(to_integer(unsigned(rs1)));

    dato2 <= CERO when rs2 = "00000" else
             dato_escritura when (escribir = '1' and rd = rs2) else
             regs(to_integer(unsigned(rs2)));

    reg_v0 <= regs(2);
    reg_a0 <= regs(4);
end architecture;

-- ==================== extension_inmediato.vhd ====================
-- ============================================================
--  Extensión del inmediato de 16 bits a 32:
--    andi, ori, xori -> con ceros
--    lui             -> inmediato en los 16 bits altos
--    el resto        -> con signo (addiu, slti, lw, sw, beq...)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity extension_inmediato is
    port (
        instr     : in  palabra;
        inmediato : out palabra
    );
end entity;

architecture comportamiento of extension_inmediato is
begin
    process (instr)
        variable opcode : std_logic_vector(5 downto 0);
        variable imm16  : std_logic_vector(15 downto 0);
    begin
        opcode := instr(31 downto 26);
        imm16  := instr(15 downto 0);
        case opcode is
            when "001100" | "001101" | "001110" =>          -- andi, ori, xori
                inmediato <= x"0000" & imm16;
            when "001111" =>                                -- lui
                inmediato <= imm16 & x"0000";
            when others =>
                inmediato <= std_logic_vector(resize(signed(imm16), 32));
        end case;
    end process;
end architecture;

-- ==================== unidad_control.vhd ====================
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

-- ==================== unidad_adelantamiento.vhd ====================
-- ============================================================
--  Unidad de adelantamiento (Forwarding unit), etapa EX.
--  Si un operando de la instrucción en EX lo está produciendo una
--  instrucción anterior que aún no llega a WB, se toma el valor de:
--    "10" -> registro EX/MEM   (instrucción inmediatamente anterior)
--    "01" -> registro MEM/WB   (dos instrucciones antes)
--    "00" -> banco de registros (sin riesgo)
--  EX/MEM tiene prioridad porque es el valor más reciente.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

entity unidad_adelantamiento is
    port (
        id_ex_rs1, id_ex_rs2 : in  dir_reg;     -- rs, rt de la instrucción en EX
        ex_mem_reg_write     : in  std_logic;
        ex_mem_rd            : in  dir_reg;
        mem_wb_reg_write     : in  std_logic;
        mem_wb_rd            : in  dir_reg;
        adelantar_a          : out std_logic_vector(1 downto 0);
        adelantar_b          : out std_logic_vector(1 downto 0)
    );
end entity;

architecture comportamiento of unidad_adelantamiento is
begin
    adelantar_a <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd /= "00000" and ex_mem_rd = id_ex_rs1) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd /= "00000" and mem_wb_rd = id_ex_rs1) else
                   "00";

    adelantar_b <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd /= "00000" and ex_mem_rd = id_ex_rs2) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd /= "00000" and mem_wb_rd = id_ex_rs2) else
                   "00";
end architecture;

-- ==================== unidad_riesgos.vhd ====================
-- ============================================================
--  Unidad de detección de riesgos (Hazard detection unit), etapa ID.
--  Genera 'detener' (stall): el PC y IF/ID se congelan y en ID/EX
--  se inserta una burbuja.
--
--  Casos:
--   1. Load-use: la instrucción en EX es una carga (lw) y la de ID usa
--      su resultado. Ejemplo:   lw  $3, 0($1)
--                               add $4, $3, $2   <- 1 ciclo de espera
--   2. Salto en ID: los saltos se resuelven en ID (comparador '='), así que
--      sus operandos deben estar listos en ID:
--        - si los produce la instrucción en EX (aún no calculada)  -> esperar
--        - si los produce una carga que está en MEM                -> esperar
--      (si el productor está en MEM y no es carga, se adelanta desde EX/MEM;
--       si está en WB, lo resuelve el bypass del banco de registros)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.mips_pkg.all;

entity unidad_riesgos is
    port (
        rs1, rs2           : in  dir_reg;     -- rs, rt
        usa_rs1, usa_rs2   : in  std_logic;
        es_salto_id        : in  std_logic;     -- beq/bne/... o jr/jalr en ID
        id_ex_mem_read     : in  std_logic;
        id_ex_reg_write    : in  std_logic;
        id_ex_rd           : in  dir_reg;
        ex_mem_mem_read    : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        detener            : out std_logic
    );
end entity;

architecture comportamiento of unidad_riesgos is
    signal dep_ex, dep_mem : std_logic;
begin
    -- ¿La instrucción en ID lee el registro que escribe la de EX / la de MEM?
    dep_ex  <= '1' when id_ex_rd /= "00000" and
                        ((usa_rs1 = '1' and id_ex_rd = rs1) or (usa_rs2 = '1' and id_ex_rd = rs2))
               else '0';
    dep_mem <= '1' when ex_mem_rd /= "00000" and
                        ((usa_rs1 = '1' and ex_mem_rd = rs1) or (usa_rs2 = '1' and ex_mem_rd = rs2))
               else '0';

    detener <= '1' when (id_ex_mem_read = '1' and dep_ex = '1') or                         -- load-use
                        (es_salto_id = '1' and id_ex_reg_write = '1' and dep_ex = '1') or   -- salto tras ALU
                        (es_salto_id = '1' and ex_mem_mem_read = '1' and dep_mem = '1')     -- salto tras carga
               else '0';
end architecture;

-- ==================== memoria_instrucciones.vhd ====================
-- ============================================================
--  Memoria de instrucciones (ROM). El programa empieza en BASE_TEXTO
--  (0x00400000, como en MARS); su contenido está en programa_pkg.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;
use work.programa_pkg.all;

entity memoria_instrucciones is
    port (
        direccion : in  palabra;
        instr     : out palabra
    );
end entity;

architecture comportamiento of memoria_instrucciones is
begin
    process (direccion)
        variable desplazamiento : unsigned(31 downto 0);
        variable indice         : natural;
    begin
        desplazamiento := unsigned(direccion) - unsigned(BASE_TEXTO);
        indice := to_integer(desplazamiento(31 downto 2));
        if unsigned(direccion) >= unsigned(BASE_TEXTO) and indice < NUM_INSTRUCCIONES then
            instr <= PROGRAMA(indice);
        else
            instr <= NOP;
        end if;
    end process;
end architecture;

-- ==================== memoria_datos.vhd ====================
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
use work.mips_pkg.all;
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

-- ==================== procesador_mips.vhd ====================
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

-- ==================== tb_procesador_mips.vhd ====================
-- ============================================================
--  Banco de pruebas (testbench): genera el reloj y el reset, ejecuta
--  el programa hasta 'syscall' y muestra el resultado de main ($a0),
--  los ciclos, las instrucciones ejecutadas y el CPI.
--
--  Con GHDL:
--     ghdl -a --std=08 programa_mips.vhd
--     ghdl -e --std=08 tb_procesador_mips
--     ghdl -r --std=08 tb_procesador_mips --wave=ondas.ghw   (ver con GTKWave)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.mips_pkg.all;

entity tb_procesador_mips is
end entity;

architecture prueba of tb_procesador_mips is
    constant PERIODO     : time := 10 ns;
    constant MAX_CICLOS  : natural := 5_000_000;

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal terminado      : std_logic;
    signal resultado      : palabra;
    signal reg_v0         : palabra;
    signal pc_actual      : palabra;
    signal instr_retirada : std_logic;
    signal simulando      : boolean := true;
begin
    cpu : entity work.procesador_mips
        port map (clk => clk, reset => reset, terminado => terminado, resultado => resultado, reg_v0 => reg_v0,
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
            report "Programa terminado. Resultado ($a0) = " &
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
