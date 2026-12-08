"""
Modelo ciclo a ciclo del procesador RISC-V segmentado (espejo de procesador_riscv.vhd).

Replica la misma lógica que el VHDL: registros IF/ID, ID/EX, EX/MEM, MEM/WB,
unidad de riesgos, unidad de adelantamiento, saltos resueltos en ID con
IF.Flush, banco de registros con bypass y fin por ecall.
Sirve para verificar el DISEÑO de la segmentación sin un simulador VHDL.
"""
from dataclasses import dataclass, replace

from pruebas.sim_maquina import RAM_BYTES, ram_inicial, sext, w

NOP = 0x00000013


@dataclass(frozen=True)
class Control:
    valida: int = 0
    reg_write: int = 0
    mem_to_reg: int = 0
    mem_read: int = 0
    mem_write: int = 0
    tam_mem: int = 0
    alu_src_a: str = "rs1"
    alu_src_b: int = 0
    alu_op: str = "add"
    enlace: int = 0
    salto_cond: int = 0
    salto: int = 0
    salto_reg: int = 0
    usa_rs1: int = 0
    usa_rs2: int = 0
    ecall: int = 0


CONTROL_NOP = Control()
OPS_F3 = {0: "add", 1: "sll", 2: "slt", 3: "sltu", 4: "xor", 5: "srl", 6: "or", 7: "and"}
OPS_M = {0: "mul", 1: "mulh", 2: "mulhsu", 3: "mulhu", 4: "div", 5: "divu", 6: "rem", 7: "remu"}


def unidad_control(instr, valida):
    if not valida:
        return CONTROL_NOP
    opc, f3, f7 = instr & 0x7F, (instr >> 12) & 7, instr >> 25
    op = OPS_F3[f3]
    if f3 == 5 and (f7 >> 5) & 1:
        op = "sra"
    c = Control(valida=1, tam_mem=f3)
    if opc == 0b0110011:
        alu = OPS_M[f3] if f7 == 1 else ("sub" if f3 == 0 and (f7 >> 5) & 1 else op)
        return replace(c, reg_write=1, usa_rs1=1, usa_rs2=1, alu_op=alu)
    if opc == 0b0010011:
        return replace(c, reg_write=1, usa_rs1=1, alu_src_b=1, alu_op=op)
    if opc == 0b0000011:
        return replace(c, reg_write=1, mem_read=1, mem_to_reg=1, usa_rs1=1, alu_src_b=1)
    if opc == 0b0100011:
        return replace(c, mem_write=1, usa_rs1=1, usa_rs2=1, alu_src_b=1)
    if opc == 0b1100011:
        return replace(c, salto_cond=1, usa_rs1=1, usa_rs2=1)
    if opc == 0b1101111:
        return replace(c, salto=1, reg_write=1, enlace=1)
    if opc == 0b1100111:
        return replace(c, salto_reg=1, reg_write=1, enlace=1, usa_rs1=1)
    if opc == 0b0110111:
        return replace(c, reg_write=1, alu_src_b=1, alu_op="pasa_b")
    if opc == 0b0010111:
        return replace(c, reg_write=1, alu_src_a="pc", alu_src_b=1)
    if opc == 0b1110011:
        return replace(c, ecall=1)
    return c


def inmediato(instr):
    opc = instr & 0x7F
    if opc == 0b0100011:
        return sext(((instr >> 25) << 5) | ((instr >> 7) & 31), 12)
    if opc == 0b1100011:
        return sext((((instr >> 31) & 1) << 12) | (((instr >> 7) & 1) << 11) |
                    (((instr >> 25) & 0x3F) << 5) | (((instr >> 8) & 0xF) << 1), 13)
    if opc in (0b0110111, 0b0010111):
        return w(instr & 0xFFFFF000)
    if opc == 0b1101111:
        return sext((((instr >> 31) & 1) << 20) | (((instr >> 12) & 0xFF) << 12) |
                    (((instr >> 20) & 1) << 11) | (((instr >> 21) & 0x3FF) << 1), 21)
    return sext(instr >> 20, 12)


def alu(a, b, op):
    ua, ub = a & 0xFFFFFFFF, b & 0xFFFFFFFF
    sh = ub & 31
    if op in ("div", "rem"):
        if b == 0:
            return -1 if op == "div" else a
        if a == -(1 << 31) and b == -1:
            return a if op == "div" else 0
        q = abs(a) // abs(b)
        q = q if (a >= 0) == (b >= 0) else -q
        return w(q if op == "div" else a - q * b)
    if op in ("divu", "remu"):
        if ub == 0:
            return -1 if op == "divu" else a
        return w(ua // ub if op == "divu" else ua % ub)
    return w({
        "add": lambda: a + b, "sub": lambda: a - b, "sll": lambda: ua << sh,
        "srl": lambda: ua >> sh, "sra": lambda: a >> sh, "xor": lambda: a ^ b,
        "or": lambda: a | b, "and": lambda: a & b, "slt": lambda: int(a < b),
        "sltu": lambda: int(ua < ub), "mul": lambda: a * b, "mulh": lambda: (a * b) >> 32,
        "mulhsu": lambda: (a * ub) >> 32, "mulhu": lambda: (ua * ub) >> 32, "pasa_b": lambda: b,
    }[op]())


class ModeloSegmentado:
    def __init__(self, imagen, max_ciclos=50_000_000):
        self.rom = imagen.texto
        self.ram = ram_inicial(imagen)
        self.regs = [0] * 32
        self.regs[2] = w(imagen.base_datos + RAM_BYTES)
        self.max_ciclos = max_ciclos
        # estado (valores tras el reset)
        self.pc = imagen.entrada
        self.fetch_detenido = 0
        self.fin = 0
        self.if_id = dict(pc=0, instr=NOP, valida=0)
        self.id_ex = dict(pc=0, d1=0, d2=0, imm=0, rs1=0, rs2=0, rd=0, ctl=CONTROL_NOP)
        self.ex_mem = dict(res=0, dato=0, rd=0, ctl=CONTROL_NOP)
        self.mem_wb = dict(dmem=0, res=0, rd=0, ctl=CONTROL_NOP)
        self.ciclos = 0
        self.instrucciones = 0
        self.burbujas_riesgo = 0
        self.saltos_tomados = 0

    def leer_mem(self, d, tam):
        d &= RAM_BYTES - 1
        p = int.from_bytes(self.ram[d & ~3:(d & ~3) + 4], "little")
        b = (p >> (8 * (d & 3))) & 0xFF
        h = (p >> (16 * ((d >> 1) & 1))) & 0xFFFF
        return {0: sext(b, 8), 1: sext(h, 16), 4: b, 5: h}.get(tam, w(p))

    def escribir_mem(self, d, tam, v):
        d &= RAM_BYTES - 1
        if tam & 3 == 0:
            self.ram[d] = v & 0xFF
        elif tam & 3 == 1:
            d &= ~1
            self.ram[d:d + 2] = (v & 0xFFFF).to_bytes(2, "little")
        else:
            d &= ~3
            self.ram[d:d + 4] = (v & 0xFFFFFFFF).to_bytes(4, "little")

    def ciclo(self):
        if_id, id_ex, ex_mem, mem_wb = self.if_id, self.id_ex, self.ex_mem, self.mem_wb
        # ---------- combinacional ----------
        k = (self.pc & 0xFFFFFFFF) >> 2
        instr_if = self.rom[k] if k < len(self.rom) else NOP
        ins = if_id["instr"]
        rs1, rs2, rd = (ins >> 15) & 31, (ins >> 20) & 31, (ins >> 7) & 31
        ctl = unidad_control(ins, if_id["valida"])
        imm = inmediato(ins)
        # WB
        wctl = mem_wb["ctl"]
        wb_dato = mem_wb["dmem"] if wctl.mem_to_reg else mem_wb["res"]
        wb_we = wctl.reg_write and not self.fin

        def leer_reg(r):
            if r == 0:
                return 0
            if wb_we and mem_wb["rd"] == r:
                return wb_dato
            return self.regs[r]

        d1, d2 = leer_reg(rs1), leer_reg(rs2)
        # unidad de riesgos
        es_salto = ctl.salto_cond or ctl.salto_reg
        e_rd, m_rd = id_ex["rd"], ex_mem["rd"]
        dep_ex = e_rd != 0 and ((ctl.usa_rs1 and e_rd == rs1) or (ctl.usa_rs2 and e_rd == rs2))
        dep_mem = m_rd != 0 and ((ctl.usa_rs1 and m_rd == rs1) or (ctl.usa_rs2 and m_rd == rs2))
        detener = (id_ex["ctl"].mem_read and dep_ex) or \
                  (es_salto and id_ex["ctl"].reg_write and dep_ex) or \
                  (es_salto and ex_mem["ctl"].mem_read and dep_mem)
        # comparador en ID con adelantamiento desde EX/MEM
        mctl = ex_mem["ctl"]
        fwd_id = lambda r, d: ex_mem["res"] if (mctl.reg_write and not mctl.mem_read and m_rd != 0 and m_rd == r) else d
        v1, v2 = fwd_id(rs1, d1), fwd_id(rs2, d2)
        f3 = (ins >> 12) & 7
        u1, u2 = v1 & 0xFFFFFFFF, v2 & 0xFFFFFFFF
        cond = {0: v1 == v2, 1: v1 != v2, 4: v1 < v2, 5: v1 >= v2, 6: u1 < u2, 7: u1 >= u2}.get(f3, u1 >= u2)
        destino = w((v1 + imm) & ~1) if ctl.salto_reg else w(if_id["pc"] + imm)
        tomar = not detener and (ctl.salto or ctl.salto_reg or (ctl.salto_cond and cond))
        # EX
        ectl = id_ex["ctl"]
        x_rs1, x_rs2 = id_ex["rs1"], id_ex["rs2"]

        def adelantar(r, d):
            if mctl.reg_write and m_rd != 0 and m_rd == r:
                return ex_mem["res"]
            if wctl.reg_write and mem_wb["rd"] != 0 and mem_wb["rd"] == r:
                return wb_dato
            return d

        fa, fb = adelantar(x_rs1, id_ex["d1"]), adelantar(x_rs2, id_ex["d2"])
        op_a = id_ex["pc"] if ectl.alu_src_a == "pc" else fa
        op_b = id_ex["imm"] if ectl.alu_src_b else fb
        ex_res = w(id_ex["pc"] + 4) if ectl.enlace else alu(op_a, op_b, ectl.alu_op)
        # MEM
        dmem = self.leer_mem(ex_mem["res"], mctl.tam_mem) if mctl.mem_read else 0

        # ---------- flanco de subida ----------
        if wb_we and mem_wb["rd"] != 0:
            self.regs[mem_wb["rd"]] = wb_dato
        if mctl.mem_write:
            self.escribir_mem(ex_mem["res"], mctl.tam_mem, ex_mem["dato"])
        if wctl.valida and not self.fin:
            self.instrucciones += 1
        if detener:
            self.burbujas_riesgo += 1
        if tomar:
            self.saltos_tomados += 1

        nuevo_fin = 1 if wctl.ecall else 0
        if not detener:
            if tomar:
                self.pc = destino
            elif not self.fetch_detenido and not ctl.ecall:
                self.pc = w(self.pc + 4)
            if tomar or ctl.ecall or self.fetch_detenido:
                self.if_id = dict(pc=if_id["pc"], instr=NOP, valida=0)
            else:
                self.if_id = dict(pc=self.pc_anterior(), instr=instr_if, valida=1)
            if ctl.ecall:
                self.fetch_detenido = 1
        self.id_ex = dict(pc=if_id["pc"], d1=d1, d2=d2, imm=imm, rs1=rs1, rs2=rs2,
                          rd=0 if detener else rd, ctl=CONTROL_NOP if detener else ctl)
        self.ex_mem = dict(res=ex_res, dato=fb, rd=id_ex["rd"], ctl=ectl)
        self.mem_wb = dict(dmem=dmem, res=ex_mem["res"], rd=m_rd, ctl=mctl)
        if nuevo_fin:
            self.fin = 1

    def pc_anterior(self):
        return self._pc_ciclo

    def ejecutar(self):
        while not self.fin:
            self.ciclos += 1
            if self.ciclos > self.max_ciclos:
                raise RuntimeError("el programa no terminó")
            self._pc_ciclo = self.pc
            self.ciclo()
        return self.regs[10]
