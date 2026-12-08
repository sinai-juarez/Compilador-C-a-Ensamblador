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
