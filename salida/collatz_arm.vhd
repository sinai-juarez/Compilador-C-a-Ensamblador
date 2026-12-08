-- ############################################################
--  Procesador ARM segmentado + programa compilado
--  Archivo generado por el compilador C -> ARM -> VHDL
--  Simular:  ghdl -a --std=08 <archivo>.vhd
--            ghdl -e --std=08 tb_procesador_arm
--            ghdl -r --std=08 tb_procesador_arm
-- ############################################################

-- ==================== arm_pkg.vhd ====================
-- ============================================================
--  arm_pkg: tipos, constantes y funciones del procesador ARM
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;

package arm_pkg is
    subtype palabra is std_logic_vector(31 downto 0);
    subtype dir_reg is std_logic_vector(3 downto 0);   -- r0..r15
    subtype op_alu  is std_logic_vector(4 downto 0);
    subtype t_cond  is std_logic_vector(3 downto 0);

    constant CERO : palabra := (others => '0');
    constant NOP  : palabra := x"E1A00000";             -- mov r0, r0
    constant COND_SIEMPRE : t_cond := "1110";           -- al

    -- Operaciones de la ALU: '0' & opcode ARM para procesamiento de datos,
    -- y operaciones extra con el bit 4 en '1'.
    constant ALU_AND  : op_alu := "00000";
    constant ALU_EOR  : op_alu := "00001";
    constant ALU_SUB  : op_alu := "00010";
    constant ALU_RSB  : op_alu := "00011";
    constant ALU_ADD  : op_alu := "00100";
    constant ALU_ADC  : op_alu := "00101";
    constant ALU_SBC  : op_alu := "00110";
    constant ALU_RSC  : op_alu := "00111";
    constant ALU_TST  : op_alu := "01000";
    constant ALU_TEQ  : op_alu := "01001";
    constant ALU_CMP  : op_alu := "01010";
    constant ALU_CMN  : op_alu := "01011";
    constant ALU_ORR  : op_alu := "01100";
    constant ALU_MOV  : op_alu := "01101";
    constant ALU_BIC  : op_alu := "01110";
    constant ALU_MVN  : op_alu := "01111";
    constant ALU_MUL  : op_alu := "10000";
    constant ALU_MOVT : op_alu := "10001";             -- (inm << 16) | B[15:0]
    constant ALU_SXTB : op_alu := "10010";             -- extiende el signo del byte bajo de B

    -- Señales de control que viajan por la segmentación
    type t_control is record
        valida        : std_logic;                     -- '0' = burbuja
        cond          : t_cond;                        -- condición (bits 31-28)
        reg_write     : std_logic;                     -- WB
        mem_to_reg    : std_logic;                     -- WB
        mem_read      : std_logic;                     -- MEM
        mem_write     : std_logic;                     -- MEM
        tam_mem       : std_logic_vector(2 downto 0);  -- MEM: 000 sb/ldrsb, 001 h/ldrsh, 010 palabra, 100 ldrb, 101 ldrh
        alu_op        : op_alu;                        -- EX
        src_b_inm     : std_logic;                     -- EX: B = inmediato (1) o registro desplazado (0)
        inm_rotado    : std_logic;                     -- EX: el inmediato se rotó (su bit 31 es el acarreo)
        desp_tipo     : std_logic_vector(1 downto 0);  -- EX: LSL, LSR, ASR, ROR
        desp_por_reg  : std_logic;                     -- EX: cantidad = Rs[7:0] (puerto A)
        fija_banderas : std_logic;                     -- EX: bit S (o cmp/tst...)
        enlace        : std_logic;                     -- EX: resultado = PC + 4 (bl)
        salto         : std_logic;                     -- ID: b, bl
        salto_reg     : std_logic;                     -- ID: bx
        usa_ra        : std_logic;                     -- lee el puerto A
        usa_rb        : std_logic;                     -- lee el puerto B
        svc           : std_logic;                     -- fin del programa
    end record;

    constant CONTROL_NOP : t_control := (
        valida => '0', cond => COND_SIEMPRE, reg_write => '0', mem_to_reg => '0', mem_read => '0',
        mem_write => '0', tam_mem => "010", alu_op => ALU_MOV, src_b_inm => '0', inm_rotado => '0',
        desp_tipo => "00", desp_por_reg => '0', fija_banderas => '0', enlace => '0', salto => '0',
        salto_reg => '0', usa_ra => '0', usa_rb => '0', svc => '0');

    -- ¿Se cumple la condición con las banderas N Z C V?
    function condicion_cumple(c : t_cond; n, z, cy, v : std_logic) return std_logic;
end package;

package body arm_pkg is
    function condicion_cumple(c : t_cond; n, z, cy, v : std_logic) return std_logic is
        variable r : boolean;
    begin
        case c is
            when "0000" => r := z = '1';                          -- eq
            when "0001" => r := z = '0';                          -- ne
            when "0010" => r := cy = '1';                         -- hs/cs
            when "0011" => r := cy = '0';                         -- lo/cc
            when "0100" => r := n = '1';                          -- mi
            when "0101" => r := n = '0';                          -- pl
            when "0110" => r := v = '1';                          -- vs
            when "0111" => r := v = '0';                          -- vc
            when "1000" => r := cy = '1' and z = '0';             -- hi
            when "1001" => r := cy = '0' or z = '1';              -- ls
            when "1010" => r := n = v;                            -- ge
            when "1011" => r := n /= v;                           -- lt
            when "1100" => r := z = '0' and n = v;                -- gt
            when "1101" => r := z = '1' or n /= v;                -- le
            when others => r := true;                             -- al
        end case;
        if r then return '1'; else return '0'; end if;
    end function;
end package body;

-- ==================== programa_pkg.vhd ====================
-- ============================================================
--  programa_pkg: PROGRAMA COMPILADO (generado automáticamente)
--  ROM de instrucciones: 143 palabras
--  RAM de datos: 64 KB, datos iniciales: 1028 bytes en 0x10010000
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.arm_pkg.all;

package programa_pkg is
    constant NUM_INSTRUCCIONES : natural := 143;
    constant BASE_TEXTO        : palabra := x"00000000";   -- dirección de la 1ª instrucción
    constant DIR_ENTRADA       : palabra := x"00000000";   -- _start
    constant SP_INICIAL        : palabra := x"10020000";   -- pila: final de la RAM
    constant PALABRAS_RAM      : natural := 16384;

    type t_rom is array (0 to NUM_INSTRUCCIONES - 1) of palabra;
    type t_ram is array (0 to PALABRAS_RAM - 1) of palabra;

    constant PROGRAMA : t_rom := (
        -- _start:
            0 => x"EB00003F",   -- 0x00000000: bl main
            1 => x"E3A07001",   -- 0x00000004: mov r7, #1
            2 => x"EF000000",   -- 0x00000008: svc #0
        -- _fin_programa:
            3 => x"EAFFFFFE",   -- 0x0000000c: b _fin_programa
        -- pasos_collatz:
            4 => x"E24DD008",   -- 0x00000010: sub sp, sp, #8
            5 => x"E58DE004",   -- 0x00000014: str lr, [sp, #4]
            6 => x"E58DB000",   -- 0x00000018: str fp, [sp]
            7 => x"E1A0B00D",   -- 0x0000001c: mov fp, sp
            8 => x"E24DD028",   -- 0x00000020: sub sp, sp, #40
            9 => x"E50B0004",   -- 0x00000024: str r0, [fp, #-4]
           10 => x"E3A00000",   -- 0x00000028: mov r0, #0
           11 => x"E50B0008",   -- 0x0000002c: str r0, [fp, #-8]
        -- _L1:
           12 => x"E51B1004",   -- 0x00000030: ldr r1, [fp, #-4]
           13 => x"E3510001",   -- 0x00000034: cmp r1, #1
           14 => x"E3A00000",   -- 0x00000038: mov r0, #0
           15 => x"13A00001",   -- 0x0000003c: movne r0, #1
           16 => x"E50B000C",   -- 0x00000040: str r0, [fp, #-12]
           17 => x"E51B000C",   -- 0x00000044: ldr r0, [fp, #-12]
           18 => x"E3500000",   -- 0x00000048: cmp r0, #0
           19 => x"0A000026",   -- 0x0000004c: beq _L2
           20 => x"E51B1004",   -- 0x00000050: ldr r1, [fp, #-4]
           21 => x"E3A02002",   -- 0x00000054: mov r2, #2
           22 => x"E1A00001",   -- 0x00000058: mov r0, r1
           23 => x"E1A01002",   -- 0x0000005c: mov r1, r2
           24 => x"EB000057",   -- 0x00000060: bl __division
           25 => x"E1A00001",   -- 0x00000064: mov r0, r1
           26 => x"E50B0010",   -- 0x00000068: str r0, [fp, #-16]
           27 => x"E51B1010",   -- 0x0000006c: ldr r1, [fp, #-16]
           28 => x"E3510000",   -- 0x00000070: cmp r1, #0
           29 => x"E3A00000",   -- 0x00000074: mov r0, #0
           30 => x"03A00001",   -- 0x00000078: moveq r0, #1
           31 => x"E50B0014",   -- 0x0000007c: str r0, [fp, #-20]
           32 => x"E51B0014",   -- 0x00000080: ldr r0, [fp, #-20]
           33 => x"E3500000",   -- 0x00000084: cmp r0, #0
           34 => x"0A000008",   -- 0x00000088: beq _L3
           35 => x"E51B1004",   -- 0x0000008c: ldr r1, [fp, #-4]
           36 => x"E3A02002",   -- 0x00000090: mov r2, #2
           37 => x"E1A00001",   -- 0x00000094: mov r0, r1
           38 => x"E1A01002",   -- 0x00000098: mov r1, r2
           39 => x"EB000048",   -- 0x0000009c: bl __division
           40 => x"E50B0018",   -- 0x000000a0: str r0, [fp, #-24]
           41 => x"E51B0018",   -- 0x000000a4: ldr r0, [fp, #-24]
           42 => x"E50B0004",   -- 0x000000a8: str r0, [fp, #-4]
           43 => x"EA000008",   -- 0x000000ac: b _L4
        -- _L3:
           44 => x"E3A01003",   -- 0x000000b0: mov r1, #3
           45 => x"E51B2004",   -- 0x000000b4: ldr r2, [fp, #-4]
           46 => x"E0000291",   -- 0x000000b8: mul r0, r1, r2
           47 => x"E50B001C",   -- 0x000000bc: str r0, [fp, #-28]
           48 => x"E51B101C",   -- 0x000000c0: ldr r1, [fp, #-28]
           49 => x"E2810001",   -- 0x000000c4: add r0, r1, #1
           50 => x"E50B0020",   -- 0x000000c8: str r0, [fp, #-32]
           51 => x"E51B0020",   -- 0x000000cc: ldr r0, [fp, #-32]
           52 => x"E50B0004",   -- 0x000000d0: str r0, [fp, #-4]
        -- _L4:
           53 => x"E51B1008",   -- 0x000000d4: ldr r1, [fp, #-8]
           54 => x"E2810001",   -- 0x000000d8: add r0, r1, #1
           55 => x"E50B0024",   -- 0x000000dc: str r0, [fp, #-36]
           56 => x"E51B0024",   -- 0x000000e0: ldr r0, [fp, #-36]
           57 => x"E50B0008",   -- 0x000000e4: str r0, [fp, #-8]
           58 => x"EAFFFFD0",   -- 0x000000e8: b _L1
        -- _L2:
           59 => x"E51B0008",   -- 0x000000ec: ldr r0, [fp, #-8]
        -- _fin_pasos_collatz:
           60 => x"E1A0D00B",   -- 0x000000f0: mov sp, fp
           61 => x"E59DE004",   -- 0x000000f4: ldr lr, [sp, #4]
           62 => x"E59DB000",   -- 0x000000f8: ldr fp, [sp]
           63 => x"E28DD008",   -- 0x000000fc: add sp, sp, #8
           64 => x"E12FFF1E",   -- 0x00000100: bx lr
        -- main:
           65 => x"E24DD008",   -- 0x00000104: sub sp, sp, #8
           66 => x"E58DE004",   -- 0x00000108: str lr, [sp, #4]
           67 => x"E58DB000",   -- 0x0000010c: str fp, [sp]
           68 => x"E1A0B00D",   -- 0x00000110: mov fp, sp
           69 => x"E24DD028",   -- 0x00000114: sub sp, sp, #40
           70 => x"E3A0001B",   -- 0x00000118: mov r0, #27
           71 => x"E50B0004",   -- 0x0000011c: str r0, [fp, #-4]
           72 => x"E51B0004",   -- 0x00000120: ldr r0, [fp, #-4]
           73 => x"EBFFFFB9",   -- 0x00000124: bl pasos_collatz
           74 => x"E50B000C",   -- 0x00000128: str r0, [fp, #-12]
           75 => x"E51B000C",   -- 0x0000012c: ldr r0, [fp, #-12]
           76 => x"E50B0008",   -- 0x00000130: str r0, [fp, #-8]
           77 => x"E3000000",   -- 0x00000134: ldr r0, =__salida
           78 => x"E3410001",   -- 0x00000138: ldr r0, =__salida  (cont.)
           79 => x"E50B0010",   -- 0x0000013c: str r0, [fp, #-16]
           80 => x"E300C400",   -- 0x00000140: ldr ip, =__n_salida
           81 => x"E341C001",   -- 0x00000144: ldr ip, =__n_salida  (cont.)
           82 => x"E59C0000",   -- 0x00000148: ldr r0, [ip]
           83 => x"E50B0014",   -- 0x0000014c: str r0, [fp, #-20]
           84 => x"E300C400",   -- 0x00000150: ldr ip, =__n_salida
           85 => x"E341C001",   -- 0x00000154: ldr ip, =__n_salida  (cont.)
           86 => x"E59C1000",   -- 0x00000158: ldr r1, [ip]
           87 => x"E2810001",   -- 0x0000015c: add r0, r1, #1
           88 => x"E50B0018",   -- 0x00000160: str r0, [fp, #-24]
           89 => x"E51B0018",   -- 0x00000164: ldr r0, [fp, #-24]
           90 => x"E300C400",   -- 0x00000168: ldr ip, =__n_salida
           91 => x"E341C001",   -- 0x0000016c: ldr ip, =__n_salida  (cont.)
           92 => x"E58C0000",   -- 0x00000170: str r0, [ip]
           93 => x"E51B1014",   -- 0x00000174: ldr r1, [fp, #-20]
           94 => x"E20100FF",   -- 0x00000178: and r0, r1, #255
           95 => x"E50B001C",   -- 0x0000017c: str r0, [fp, #-28]
           96 => x"E51B101C",   -- 0x00000180: ldr r1, [fp, #-28]
           97 => x"E3A02004",   -- 0x00000184: mov r2, #4
           98 => x"E0000291",   -- 0x00000188: mul r0, r1, r2
           99 => x"E50B0020",   -- 0x0000018c: str r0, [fp, #-32]
          100 => x"E51B1010",   -- 0x00000190: ldr r1, [fp, #-16]
          101 => x"E51B2020",   -- 0x00000194: ldr r2, [fp, #-32]
          102 => x"E0810002",   -- 0x00000198: add r0, r1, r2
          103 => x"E50B0024",   -- 0x0000019c: str r0, [fp, #-36]
          104 => x"E51B1024",   -- 0x000001a0: ldr r1, [fp, #-36]
          105 => x"E51B2008",   -- 0x000001a4: ldr r2, [fp, #-8]
          106 => x"E5812000",   -- 0x000001a8: str r2, [r1]
          107 => x"E51B0008",   -- 0x000001ac: ldr r0, [fp, #-8]
        -- _fin_main:
          108 => x"E1A0D00B",   -- 0x000001b0: mov sp, fp
          109 => x"E59DE004",   -- 0x000001b4: ldr lr, [sp, #4]
          110 => x"E59DB000",   -- 0x000001b8: ldr fp, [sp]
          111 => x"E28DD008",   -- 0x000001bc: add sp, sp, #8
          112 => x"E12FFF1E",   -- 0x000001c0: bx lr
        -- __division:
          113 => x"E24DD008",   -- 0x000001c4: sub sp, sp, #8
          114 => x"E58D4004",   -- 0x000001c8: str r4, [sp, #4]
          115 => x"E58D5000",   -- 0x000001cc: str r5, [sp]
          116 => x"E0204001",   -- 0x000001d0: eor r4, r0, r1
          117 => x"E1A05000",   -- 0x000001d4: mov r5, r0
          118 => x"E3500000",   -- 0x000001d8: cmp r0, #0
          119 => x"B2600000",   -- 0x000001dc: rsblt r0, r0, #0
          120 => x"E3510000",   -- 0x000001e0: cmp r1, #0
          121 => x"B2611000",   -- 0x000001e4: rsblt r1, r1, #0
          122 => x"E3A02000",   -- 0x000001e8: mov r2, #0
          123 => x"E3A03000",   -- 0x000001ec: mov r3, #0
          124 => x"E3A0C020",   -- 0x000001f0: mov ip, #32
        -- __division_ciclo:
          125 => x"E1B00080",   -- 0x000001f4: lsls r0, r0, #1
          126 => x"E0A33003",   -- 0x000001f8: adc r3, r3, r3
          127 => x"E1A02082",   -- 0x000001fc: lsl r2, r2, #1
          128 => x"E1530001",   -- 0x00000200: cmp r3, r1
          129 => x"20433001",   -- 0x00000204: subhs r3, r3, r1
          130 => x"23822001",   -- 0x00000208: orrhs r2, r2, #1
          131 => x"E25CC001",   -- 0x0000020c: subs ip, ip, #1
          132 => x"1AFFFFF7",   -- 0x00000210: bne __division_ciclo
          133 => x"E3540000",   -- 0x00000214: cmp r4, #0
          134 => x"B2622000",   -- 0x00000218: rsblt r2, r2, #0
          135 => x"E3550000",   -- 0x0000021c: cmp r5, #0
          136 => x"B2633000",   -- 0x00000220: rsblt r3, r3, #0
          137 => x"E1A00002",   -- 0x00000224: mov r0, r2
          138 => x"E1A01003",   -- 0x00000228: mov r1, r3
          139 => x"E59D4004",   -- 0x0000022c: ldr r4, [sp, #4]
          140 => x"E59D5000",   -- 0x00000230: ldr r5, [sp]
          141 => x"E28DD008",   -- 0x00000234: add sp, sp, #8
          142 => x"E12FFF1E"    -- 0x00000238: bx lr
    );

    constant DATOS_INICIALES : t_ram := (
            0 => x"00000000",   -- __salida
          256 => x"00000000",   -- __n_salida
        others => (others => '0')
    );
end package;

-- ==================== desplazador.vhd ====================
-- ============================================================
--  Barrel shifter de ARM: desplaza el operando B antes de la ALU
--  y calcula el acarreo de salida (usado por lsls, adc...).
--    tipo: 00 LSL, 01 LSR, 10 ASR, 11 ROR
--    Con cantidad inmediata 0:  LSL #0 = sin cambio,
--                               LSR/ASR #0 = #32,  ROR #0 = RRX
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity desplazador is
    port (
        valor        : in  palabra;
        tipo         : in  std_logic_vector(1 downto 0);
        cantidad     : in  std_logic_vector(7 downto 0);   -- imm5 o Rs[7:0]
        por_registro : in  std_logic;
        carry_in     : in  std_logic;
        resultado    : out palabra;
        carry_out    : out std_logic
    );
end entity;

architecture comportamiento of desplazador is
begin
    process (valor, tipo, cantidad, por_registro, carry_in)
        variable n : natural range 0 to 255;
        variable u : unsigned(31 downto 0);
        variable r : unsigned(31 downto 0);
        variable c : std_logic;
    begin
        u := unsigned(valor);
        n := to_integer(unsigned(cantidad));
        r := u;
        c := carry_in;
        if por_registro = '0' and n = 0 then
            case tipo is
                when "00" => null;                                       -- LSL #0
                when "01" => r := (others => '0'); c := u(31);            -- LSR #32
                when "10" => r := (others => u(31)); c := u(31);          -- ASR #32
                when others =>                                           -- RRX
                    r := carry_in & u(31 downto 1); c := u(0);
            end case;
        elsif n /= 0 then
            case tipo is
                when "00" =>                                             -- LSL
                    if n < 32 then
                        r := shift_left(u, n); c := u(32 - n);
                    elsif n = 32 then
                        r := (others => '0'); c := u(0);
                    else
                        r := (others => '0'); c := '0';
                    end if;
                when "01" =>                                             -- LSR
                    if n < 32 then
                        r := shift_right(u, n); c := u(n - 1);
                    elsif n = 32 then
                        r := (others => '0'); c := u(31);
                    else
                        r := (others => '0'); c := '0';
                    end if;
                when "10" =>                                             -- ASR
                    if n < 32 then
                        r := unsigned(shift_right(signed(u), n)); c := u(n - 1);
                    else
                        r := (others => u(31)); c := u(31);
                    end if;
                when others =>                                           -- ROR
                    if n mod 32 = 0 then
                        c := u(31);
                    else
                        r := rotate_right(u, n mod 32); c := r(31);
                    end if;
            end case;
        end if;
        resultado <= std_logic_vector(r);
        carry_out <= c;
    end process;
end architecture;

-- ==================== alu.vhd ====================
-- ============================================================
--  ALU ARM: las 16 operaciones de procesamiento de datos, mul, movt
--  y sxtb. Calcula también las banderas N Z C V.
--    - aritméticas (add, sub, cmp, adc...): C y V del sumador
--    - lógicas (and, orr, mov...):          C del desplazador, V sin cambio
--  Restar: a - b = a + not(b) + 1  (C = 1 significa "sin préstamo")
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity alu is
    port (
        a, b       : in  palabra;       -- b ya pasó por el desplazador (o es un inmediato)
        inm        : in  palabra;       -- inmediato (para movt)
        operacion  : in  op_alu;
        c_in       : in  std_logic;     -- bandera C actual (adc, sbc, rsc)
        c_desp     : in  std_logic;     -- acarreo del desplazador / inmediato rotado
        v_in       : in  std_logic;     -- bandera V actual
        resultado  : out palabra;
        n, z, c, v : out std_logic
    );
end entity;

architecture comportamiento of alu is
begin
    process (a, b, inm, operacion, c_in, c_desp, v_in)
        variable x, y   : unsigned(31 downto 0);
        variable cin    : unsigned(0 downto 0);
        variable suma   : unsigned(32 downto 0);
        variable r      : palabra;
        variable cr, vr : std_logic;
        variable aritm  : boolean;
        variable prod   : unsigned(63 downto 0);
    begin
        aritm := true;
        x := unsigned(a);
        y := unsigned(b);
        cin := "0";
        -- Operandos del sumador según la operación
        case operacion is
            when ALU_SUB | ALU_CMP => y := not unsigned(b); cin := "1";
            when ALU_RSB           => x := unsigned(b); y := not unsigned(a); cin := "1";
            when ALU_ADD | ALU_CMN => null;
            when ALU_ADC           => cin(0) := c_in;
            when ALU_SBC           => y := not unsigned(b); cin(0) := c_in;
            when ALU_RSC           => x := unsigned(b); y := not unsigned(a); cin(0) := c_in;
            when others            => aritm := false;
        end case;
        suma := ('0' & x) + ('0' & y) + cin;

        cr := c_desp;
        vr := v_in;
        if aritm then
            r  := std_logic_vector(suma(31 downto 0));
            cr := suma(32);
            vr := (x(31) xnor y(31)) and (x(31) xor suma(31));     -- desbordamiento con signo
        else
            case operacion is
                when ALU_AND | ALU_TST => r := a and b;
                when ALU_EOR | ALU_TEQ => r := a xor b;
                when ALU_ORR           => r := a or b;
                when ALU_MOV           => r := b;
                when ALU_BIC           => r := a and not b;
                when ALU_MVN           => r := not b;
                when ALU_MUL =>
                    prod := unsigned(a) * unsigned(b);
                    r := std_logic_vector(prod(31 downto 0));
                    cr := c_in;
                when ALU_MOVT          => r := inm(15 downto 0) & b(15 downto 0);
                when ALU_SXTB          => r := std_logic_vector(resize(signed(b(7 downto 0)), 32));
                when others            => r := CERO;
            end case;
        end if;

        resultado <= r;
        n <= r(31);
        if r = CERO then z <= '1'; else z <= '0'; end if;
        c <= cr;
        v <= vr;
    end process;
end architecture;

-- ==================== banco_registros.vhd ====================
-- ============================================================
--  Banco de registros ARM: r0..r14 (r13 = sp, r14 = lr).
--  A diferencia de RISC-V y MIPS, r0 es un registro normal.
--  r15 (pc) no se guarda aquí: leerlo da PC + 8 (se resuelve en ID).
--  Escritura en el flanco de subida (WB) y lectura con bypass.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity banco_registros is
    generic (SP_INICIAL : palabra);
    port (
        clk, reset    : in  std_logic;
        ra, rb        : in  dir_reg;
        dato_a, dato_b: out palabra;
        escribir      : in  std_logic;
        rd            : in  dir_reg;
        dato_escritura: in  palabra;
        reg_r0        : out palabra            -- resultado del programa
    );
end entity;

architecture comportamiento of banco_registros is
    type t_registros is array (0 to 15) of palabra;
    signal regs : t_registros := (others => CERO);
begin
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                regs <= (others => CERO);
                regs(13) <= SP_INICIAL;                         -- sp
            elsif escribir = '1' and rd /= "1111" then
                regs(to_integer(unsigned(rd))) <= dato_escritura;
            end if;
        end if;
    end process;

    dato_a <= dato_escritura when (escribir = '1' and rd = ra) else regs(to_integer(unsigned(ra)));
    dato_b <= dato_escritura when (escribir = '1' and rd = rb) else regs(to_integer(unsigned(rb)));
    reg_r0 <= regs(0);
end architecture;

-- ==================== unidad_control.vhd ====================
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

-- ==================== unidad_adelantamiento.vhd ====================
-- ============================================================
--  Unidad de adelantamiento (Forwarding unit), etapa EX.
--    "10" -> desde EX/MEM,  "01" -> desde MEM/WB,  "00" -> banco de registros
--  En ARM r0 es un registro normal, así que no hay caso especial para el
--  registro 0. Una instrucción condicional que no se ejecutó llega con
--  reg_write = '0' y no se adelanta.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.arm_pkg.all;

entity unidad_adelantamiento is
    port (
        id_ex_ra, id_ex_rb : in  dir_reg;
        ex_mem_reg_write   : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        mem_wb_reg_write   : in  std_logic;
        mem_wb_rd          : in  dir_reg;
        adelantar_a        : out std_logic_vector(1 downto 0);
        adelantar_b        : out std_logic_vector(1 downto 0)
    );
end entity;

architecture comportamiento of unidad_adelantamiento is
begin
    adelantar_a <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd = id_ex_ra) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd = id_ex_ra) else
                   "00";
    adelantar_b <= "10" when (ex_mem_reg_write = '1' and ex_mem_rd = id_ex_rb) else
                   "01" when (mem_wb_reg_write = '1' and mem_wb_rd = id_ex_rb) else
                   "00";
end architecture;

-- ==================== unidad_riesgos.vhd ====================
-- ============================================================
--  Unidad de detección de riesgos (Hazard detection unit), etapa ID.
--   1. Load-use: la instrucción en EX es un ldr y la de ID usa su resultado.
--   2. bx en ID: necesita el registro destino ya calculado:
--        - si lo produce la instrucción en EX                -> esperar
--        - si lo produce un ldr que está en MEM              -> esperar
--   (Los saltos condicionales b<cond> no esperan: las banderas se
--    adelantan desde EX hacia ID.)
--  Para la instrucción en EX se usa reg_write sin evaluar su condición
--  (todavía no se conoce), lo que a lo sumo provoca una espera de más.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.arm_pkg.all;

entity unidad_riesgos is
    port (
        ra, rb             : in  dir_reg;
        usa_ra, usa_rb     : in  std_logic;
        es_salto_reg       : in  std_logic;     -- bx en ID
        id_ex_mem_read     : in  std_logic;
        id_ex_reg_write    : in  std_logic;
        id_ex_rd           : in  dir_reg;
        ex_mem_mem_read    : in  std_logic;
        ex_mem_reg_write   : in  std_logic;
        ex_mem_rd          : in  dir_reg;
        detener            : out std_logic
    );
end entity;

architecture comportamiento of unidad_riesgos is
    signal dep_ex, dep_mem : std_logic;
begin
    dep_ex  <= '1' when id_ex_reg_write = '1' and
                        ((usa_ra = '1' and id_ex_rd = ra) or (usa_rb = '1' and id_ex_rd = rb))
               else '0';
    dep_mem <= '1' when ex_mem_reg_write = '1' and
                        ((usa_ra = '1' and ex_mem_rd = ra) or (usa_rb = '1' and ex_mem_rd = rb))
               else '0';

    detener <= '1' when (id_ex_mem_read = '1' and dep_ex = '1') or                 -- load-use
                        (es_salto_reg = '1' and dep_ex = '1') or                     -- bx tras ALU
                        (es_salto_reg = '1' and ex_mem_mem_read = '1' and dep_mem = '1')  -- bx tras ldr
               else '0';
end architecture;

-- ==================== memoria_instrucciones.vhd ====================
-- ============================================================
--  Memoria de instrucciones (ROM). El programa empieza en BASE_TEXTO
--  (0x00000000); su contenido está en programa_pkg.
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;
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
use work.arm_pkg.all;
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

-- ==================== procesador_arm.vhd ====================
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

-- ==================== tb_procesador_arm.vhd ====================
-- ============================================================
--  Banco de pruebas (testbench): genera el reloj y el reset, ejecuta
--  el programa hasta 'svc' y muestra el resultado de main (r0),
--  los ciclos, las instrucciones ejecutadas y el CPI.
--
--  Con GHDL:
--     ghdl -a --std=08 programa_arm.vhd
--     ghdl -e --std=08 tb_procesador_arm
--     ghdl -r --std=08 tb_procesador_arm --wave=ondas.ghw   (ver con GTKWave)
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.arm_pkg.all;

entity tb_procesador_arm is
end entity;

architecture prueba of tb_procesador_arm is
    constant PERIODO     : time := 10 ns;
    constant MAX_CICLOS  : natural := 5_000_000;

    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal terminado      : std_logic;
    signal resultado      : palabra;
    signal banderas       : std_logic_vector(3 downto 0);
    signal pc_actual      : palabra;
    signal instr_retirada : std_logic;
    signal simulando      : boolean := true;
begin
    cpu : entity work.procesador_arm
        port map (clk => clk, reset => reset, terminado => terminado, resultado => resultado, banderas => banderas,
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
            report "Programa terminado. Resultado (r0) = " &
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
