-- ############################################################
--  Procesador RISCV segmentado + programa compilado
--  Archivo generado por el compilador C -> RISCV -> VHDL
--  Simular:  ghdl -a --std=08 <archivo>.vhd
--            ghdl -e --std=08 tb_procesador_riscv
--            ghdl -r --std=08 tb_procesador_riscv
-- ############################################################

-- ==================== riscv_pkg.vhd ====================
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

-- ==================== programa_pkg.vhd ====================
-- ============================================================
--  programa_pkg: PROGRAMA COMPILADO (generado automáticamente)
--  ROM de instrucciones: 105 palabras
--  RAM de datos: 64 KB, datos iniciales: 1028 bytes en 0x10010000
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.riscv_pkg.all;

package programa_pkg is
    constant NUM_INSTRUCCIONES : natural := 105;
    constant BASE_TEXTO        : palabra := x"00000000";   -- dirección de la 1ª instrucción
    constant DIR_ENTRADA       : palabra := x"00000000";   -- _start
    constant SP_INICIAL        : palabra := x"10020000";   -- pila: final de la RAM
    constant PALABRAS_RAM      : natural := 16384;

    type t_rom is array (0 to NUM_INSTRUCCIONES - 1) of palabra;
    type t_ram is array (0 to PALABRAS_RAM - 1) of palabra;

    constant PROGRAMA : t_rom := (
        -- _start:
            0 => x"0E4000EF",   -- 0x00000000: call main
            1 => x"05D00893",   -- 0x00000004: li a7, 93
            2 => x"00000073",   -- 0x00000008: ecall
        -- pasos_collatz:
            3 => x"FF810113",   -- 0x0000000c: addi sp, sp, -8
            4 => x"00112223",   -- 0x00000010: sw ra, 4(sp)
            5 => x"00812023",   -- 0x00000014: sw s0, 0(sp)
            6 => x"00810413",   -- 0x00000018: addi s0, sp, 8
            7 => x"FC810113",   -- 0x0000001c: addi sp, sp, -56
            8 => x"FEA42A23",   -- 0x00000020: sw a0, -12(s0)
            9 => x"00000293",   -- 0x00000024: li t0, 0
           10 => x"FE542823",   -- 0x00000028: sw t0, -16(s0)
        -- _L1:
           11 => x"FF442303",   -- 0x0000002c: lw t1, -12(s0)
           12 => x"00100393",   -- 0x00000030: li t2, 1
           13 => x"407302B3",   -- 0x00000034: sub t0, t1, t2
           14 => x"005032B3",   -- 0x00000038: snez t0, t0
           15 => x"FE542623",   -- 0x0000003c: sw t0, -20(s0)
           16 => x"FEC42283",   -- 0x00000040: lw t0, -20(s0)
           17 => x"08028463",   -- 0x00000044: beqz t0, _L2
           18 => x"FF442303",   -- 0x00000048: lw t1, -12(s0)
           19 => x"00200393",   -- 0x0000004c: li t2, 2
           20 => x"027362B3",   -- 0x00000050: rem t0, t1, t2
           21 => x"FE542423",   -- 0x00000054: sw t0, -24(s0)
           22 => x"FE842303",   -- 0x00000058: lw t1, -24(s0)
           23 => x"00000393",   -- 0x0000005c: li t2, 0
           24 => x"407302B3",   -- 0x00000060: sub t0, t1, t2
           25 => x"0012B293",   -- 0x00000064: seqz t0, t0
           26 => x"FE542223",   -- 0x00000068: sw t0, -28(s0)
           27 => x"FE442283",   -- 0x0000006c: lw t0, -28(s0)
           28 => x"02028063",   -- 0x00000070: beqz t0, _L3
           29 => x"FF442303",   -- 0x00000074: lw t1, -12(s0)
           30 => x"00200393",   -- 0x00000078: li t2, 2
           31 => x"027342B3",   -- 0x0000007c: div t0, t1, t2
           32 => x"FE542023",   -- 0x00000080: sw t0, -32(s0)
           33 => x"FE042283",   -- 0x00000084: lw t0, -32(s0)
           34 => x"FE542A23",   -- 0x00000088: sw t0, -12(s0)
           35 => x"0280006F",   -- 0x0000008c: j _L4
        -- _L3:
           36 => x"00300313",   -- 0x00000090: li t1, 3
           37 => x"FF442383",   -- 0x00000094: lw t2, -12(s0)
           38 => x"027302B3",   -- 0x00000098: mul t0, t1, t2
           39 => x"FC542E23",   -- 0x0000009c: sw t0, -36(s0)
           40 => x"FDC42303",   -- 0x000000a0: lw t1, -36(s0)
           41 => x"00130293",   -- 0x000000a4: addi t0, t1, 1
           42 => x"FC542C23",   -- 0x000000a8: sw t0, -40(s0)
           43 => x"FD842283",   -- 0x000000ac: lw t0, -40(s0)
           44 => x"FE542A23",   -- 0x000000b0: sw t0, -12(s0)
        -- _L4:
           45 => x"FF042303",   -- 0x000000b4: lw t1, -16(s0)
           46 => x"00130293",   -- 0x000000b8: addi t0, t1, 1
           47 => x"FC542A23",   -- 0x000000bc: sw t0, -44(s0)
           48 => x"FD442283",   -- 0x000000c0: lw t0, -44(s0)
           49 => x"FE542823",   -- 0x000000c4: sw t0, -16(s0)
           50 => x"F65FF06F",   -- 0x000000c8: j _L1
        -- _L2:
           51 => x"FF042503",   -- 0x000000cc: lw a0, -16(s0)
        -- _fin_pasos_collatz:
           52 => x"FF840113",   -- 0x000000d0: addi sp, s0, -8
           53 => x"00412083",   -- 0x000000d4: lw ra, 4(sp)
           54 => x"00012403",   -- 0x000000d8: lw s0, 0(sp)
           55 => x"00810113",   -- 0x000000dc: addi sp, sp, 8
           56 => x"00008067",   -- 0x000000e0: ret
        -- main:
           57 => x"FF810113",   -- 0x000000e4: addi sp, sp, -8
           58 => x"00112223",   -- 0x000000e8: sw ra, 4(sp)
           59 => x"00812023",   -- 0x000000ec: sw s0, 0(sp)
           60 => x"00810413",   -- 0x000000f0: addi s0, sp, 8
           61 => x"FC810113",   -- 0x000000f4: addi sp, sp, -56
           62 => x"01B00293",   -- 0x000000f8: li t0, 27
           63 => x"FE542A23",   -- 0x000000fc: sw t0, -12(s0)
           64 => x"FF442503",   -- 0x00000100: lw a0, -12(s0)
           65 => x"F09FF0EF",   -- 0x00000104: call pasos_collatz
           66 => x"FEA42623",   -- 0x00000108: sw a0, -20(s0)
           67 => x"FEC42283",   -- 0x0000010c: lw t0, -20(s0)
           68 => x"FE542823",   -- 0x00000110: sw t0, -16(s0)
           69 => x"100102B7",   -- 0x00000114: la t0, __salida
           70 => x"00028293",   -- 0x00000118: la t0, __salida  (cont.)
           71 => x"FE542423",   -- 0x0000011c: sw t0, -24(s0)
           72 => x"10010FB7",   -- 0x00000120: la t6, __n_salida
           73 => x"400F8F93",   -- 0x00000124: la t6, __n_salida  (cont.)
           74 => x"000FA283",   -- 0x00000128: lw t0, 0(t6)
           75 => x"FE542223",   -- 0x0000012c: sw t0, -28(s0)
           76 => x"10010FB7",   -- 0x00000130: la t6, __n_salida
           77 => x"400F8F93",   -- 0x00000134: la t6, __n_salida  (cont.)
           78 => x"000FA303",   -- 0x00000138: lw t1, 0(t6)
           79 => x"00130293",   -- 0x0000013c: addi t0, t1, 1
           80 => x"FE542023",   -- 0x00000140: sw t0, -32(s0)
           81 => x"FE042283",   -- 0x00000144: lw t0, -32(s0)
           82 => x"10010FB7",   -- 0x00000148: la t6, __n_salida
           83 => x"400F8F93",   -- 0x0000014c: la t6, __n_salida  (cont.)
           84 => x"005FA023",   -- 0x00000150: sw t0, 0(t6)
           85 => x"FE442303",   -- 0x00000154: lw t1, -28(s0)
           86 => x"0FF37293",   -- 0x00000158: andi t0, t1, 255
           87 => x"FC542E23",   -- 0x0000015c: sw t0, -36(s0)
           88 => x"FDC42303",   -- 0x00000160: lw t1, -36(s0)
           89 => x"00400393",   -- 0x00000164: li t2, 4
           90 => x"027302B3",   -- 0x00000168: mul t0, t1, t2
           91 => x"FC542C23",   -- 0x0000016c: sw t0, -40(s0)
           92 => x"FE842303",   -- 0x00000170: lw t1, -24(s0)
           93 => x"FD842383",   -- 0x00000174: lw t2, -40(s0)
           94 => x"007302B3",   -- 0x00000178: add t0, t1, t2
           95 => x"FC542A23",   -- 0x0000017c: sw t0, -44(s0)
           96 => x"FD442303",   -- 0x00000180: lw t1, -44(s0)
           97 => x"FF042383",   -- 0x00000184: lw t2, -16(s0)
           98 => x"00732023",   -- 0x00000188: sw t2, 0(t1)
           99 => x"FF042503",   -- 0x0000018c: lw a0, -16(s0)
        -- _fin_main:
          100 => x"FF840113",   -- 0x00000190: addi sp, s0, -8
          101 => x"00412083",   -- 0x00000194: lw ra, 4(sp)
          102 => x"00012403",   -- 0x00000198: lw s0, 0(sp)
          103 => x"00810113",   -- 0x0000019c: addi sp, sp, 8
          104 => x"00008067"    -- 0x000001a0: ret
    );

    constant DATOS_INICIALES : t_ram := (
            0 => x"00000000",   -- __salida
          256 => x"00000000",   -- __n_salida
        others => (others => '0')
    );
end package;

-- ==================== alu.vhd ====================
-- ============================================================
--  ALU: operaciones de RV32I y de la extensión M (mul/div/rem)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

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
        variable sa, sb    : signed(31 downto 0);
        variable ua, ub    : unsigned(31 downto 0);
        variable desp      : natural range 0 to 31;
        variable prod_ss   : signed(63 downto 0);
        variable prod_uu   : unsigned(63 downto 0);
        variable prod_su   : signed(64 downto 0);
        variable r         : palabra;
    begin
        sa := signed(a);
        sb := signed(b);
        ua := unsigned(a);
        ub := unsigned(b);
        desp := to_integer(ub(4 downto 0));
        r := CERO;
        case operacion is
            when ALU_ADD  => r := std_logic_vector(sa + sb);
            when ALU_SUB  => r := std_logic_vector(sa - sb);
            when ALU_SLL  => r := std_logic_vector(shift_left(ua, desp));
            when ALU_SRL  => r := std_logic_vector(shift_right(ua, desp));
            when ALU_SRA  => r := std_logic_vector(shift_right(sa, desp));
            when ALU_XOR  => r := a xor b;
            when ALU_OR   => r := a or b;
            when ALU_AND  => r := a and b;
            when ALU_SLT  =>
                if sa < sb then r := x"00000001"; end if;
            when ALU_SLTU =>
                if ua < ub then r := x"00000001"; end if;
            when ALU_MUL =>
                prod_ss := sa * sb;
                r := std_logic_vector(prod_ss(31 downto 0));
            when ALU_MULH =>
                prod_ss := sa * sb;
                r := std_logic_vector(prod_ss(63 downto 32));
            when ALU_MULHU =>
                prod_uu := ua * ub;
                r := std_logic_vector(prod_uu(63 downto 32));
            when ALU_MULHSU =>
                prod_su := sa * signed('0' & ub);
                r := std_logic_vector(prod_su(63 downto 32));
            -- División: casos especiales definidos por la especificación RISC-V
            when ALU_DIV =>
                if ub = 0 then
                    r := (others => '1');                          -- x / 0 = -1
                elsif a = x"80000000" and b = x"FFFFFFFF" then
                    r := a;                                        -- desbordamiento
                else
                    r := std_logic_vector(sa / sb);                -- trunca hacia cero
                end if;
            when ALU_DIVU =>
                if ub = 0 then r := (others => '1');
                else r := std_logic_vector(ua / ub); end if;
            when ALU_REM =>
                if ub = 0 then
                    r := a;                                        -- x % 0 = x
                elsif a = x"80000000" and b = x"FFFFFFFF" then
                    r := CERO;
                else
                    r := std_logic_vector(sa rem sb);              -- signo del dividendo
                end if;
            when ALU_REMU =>
                if ub = 0 then r := a;
                else r := std_logic_vector(ua rem ub); end if;
            when ALU_PASA_B => r := b;
            when others => r := CERO;
        end case;
        resultado <= r;
    end process;
end architecture;

-- ==================== banco_registros.vhd ====================
-- ============================================================
--  Banco de registros: 32 x 32 bits, x0 siempre vale 0.
--  Escritura en el flanco de subida (etapa WB).
--  Lectura combinacional con "bypass": si en el mismo ciclo WB escribe
--  el registro que ID está leyendo, se entrega el valor nuevo
--  (equivale a escribir en la primera mitad del ciclo y leer en la segunda).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        rs1, rs2      : in  dir_reg;
        dato1, dato2  : out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_a0        : out palabra          -- x10, para ver el resultado del programa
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
                regs(2) <= SP_INICIAL;                          -- sp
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

    reg_a0 <= regs(10);
end architecture;

-- ==================== generador_inmediatos.vhd ====================
-- ============================================================
--  Imm Gen: extrae y extiende el signo del inmediato según el formato
--  I (cargas, aritmética con inmediato, jalr), S, B, U y J.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

entity generador_inmediatos is
    port (
        instr     : in  palabra;
        inmediato : out palabra
    );
end entity;

architecture comportamiento of generador_inmediatos is
begin
    process (instr)
        variable imm_s : std_logic_vector(11 downto 0);
        variable imm_b : std_logic_vector(12 downto 0);
        variable imm_j : std_logic_vector(20 downto 0);
        variable opcode : std_logic_vector(6 downto 0);
    begin
        opcode := instr(6 downto 0);
        imm_s := instr(31 downto 25) & instr(11 downto 7);
        imm_b := instr(31) & instr(7) & instr(30 downto 25) & instr(11 downto 8) & '0';
        imm_j := instr(31) & instr(19 downto 12) & instr(20) & instr(30 downto 21) & '0';
        -- resize(signed(..), 32) extiende el signo hasta 32 bits
        case opcode is
            when "0100011" =>                                       -- S: sw, sb, sh
                inmediato <= std_logic_vector(resize(signed(imm_s), 32));
            when "1100011" =>                                       -- B: beq, bne...
                inmediato <= std_logic_vector(resize(signed(imm_b), 32));
            when "0110111" | "0010111" =>                           -- U: lui, auipc
                inmediato <= instr(31 downto 12) & x"000";
            when "1101111" =>                                       -- J: jal
                inmediato <= std_logic_vector(resize(signed(imm_j), 32));
            when others =>                                          -- I
                inmediato <= std_logic_vector(resize(signed(instr(31 downto 20)), 32));
        end case;
    end process;
end architecture;

-- ==================== unidad_control.vhd ====================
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
use work.riscv_pkg.all;

entity unidad_adelantamiento is
    port (
        id_ex_rs1, id_ex_rs2 : in  dir_reg;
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
--      su resultado. Ejemplo:   lw  x3, 0(x1)
--                               add x4, x3, x2   <- 1 ciclo de espera
--   2. Salto en ID: los saltos se resuelven en ID (comparador '='), así que
--      sus operandos deben estar listos en ID:
--        - si los produce la instrucción en EX (aún no calculada)  -> esperar
--        - si los produce una carga que está en MEM                -> esperar
--      (si el productor está en MEM y no es carga, se adelanta desde EX/MEM;
--       si está en WB, lo resuelve el bypass del banco de registros)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.riscv_pkg.all;

entity unidad_riesgos is
    port (
        rs1, rs2           : in  dir_reg;
        usa_rs1, usa_rs2   : in  std_logic;
        es_salto_id        : in  std_logic;     -- beq/bne/... o jalr en ID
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
--  Memoria de instrucciones (ROM). El contenido es el programa
--  compilado, definido en programa_pkg (generado por el compilador).
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;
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
        variable indice : natural;
    begin
        indice := to_integer(unsigned(direccion(31 downto 2)));
        if indice < NUM_INSTRUCCIONES then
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
use work.riscv_pkg.all;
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

-- ==================== procesador_riscv.vhd ====================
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

-- ==================== tb_procesador_riscv.vhd ====================
-- ============================================================
--  Banco de pruebas (testbench): genera el reloj y el reset, ejecuta
--  el programa hasta 'ecall' y muestra el resultado de main (a0),
--  los ciclos, las instrucciones ejecutadas y el CPI.
--
--  Con GHDL:
--     ghdl -a --std=08 programa_riscv.vhd
--     ghdl -e --std=08 tb_procesador_riscv
--     ghdl -r --std=08 tb_procesador_riscv --wave=ondas.ghw   (ver con GTKWave)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.riscv_pkg.all;

entity tb_procesador_riscv is
end entity;

architecture prueba of tb_procesador_riscv is
    constant PERIODO     : time := 10 ns;
    constant MAX_CICLOS  : natural := 5_000_000;

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal terminado      : std_logic;
    signal resultado      : palabra;
    signal pc_actual      : palabra;
    signal instr_retirada : std_logic;
    signal simulando      : boolean := true;
begin
    cpu : entity work.procesador_riscv
        port map (clk => clk, reset => reset, terminado => terminado, resultado => resultado,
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
            report "Programa terminado. Resultado (a0) = " &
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
