"""
Modelo ciclo a ciclo del procesador MIPS segmentado (espejo de procesador_mips.vhd).

Misma lógica que el VHDL: IF/ID guarda PC+4, saltos resueltos en ID con
IF.Flush (sin ranuras de retardo), unidad de riesgos, adelantamiento,
HI/LO escritos en EX, fin por syscall (resultado = $a0).
"""
from dataclasses import dataclass, replace

from pruebas.modelo_segmentado import ModeloSegmentado
from pruebas.sim_maquina import RAM_BYTES, ram_inicial, sext, w

NOP = 0x00000000


@dataclass(frozen=True)
class Control:
    valida: int = 0
    reg_write: int = 0
    mem_to_reg: int = 0
    mem_read: int = 0
    mem_write: int = 0
    tam_mem: int = 2
    alu_src_a: int = 0          # 0 rs, 1 rt
    alu_src_b: str = "rt"       # rt / inm / shamt / rs
    alu_op: str = "add"
    op_hilo: str = ""
    lee_hilo: str = ""
    enlace: int = 0
    reg_dst: str = "rt"
    salto_cond: int = 0
    tipo_salto: str = "beq"
    salto: int = 0
    salto_reg: int = 0
    usa_rs: int = 0
    usa_rt: int = 0
    syscall: int = 0


CONTROL_NOP = Control()
FUNCT_ALU = {0x20: "add", 0x21: "add", 0x22: "sub", 0x23: "sub", 0x24: "and", 0x25: "or",
             0x26: "xor", 0x27: "nor", 0x2A: "slt", 0x2B: "sltu"}
I_ALU = {0x08: "add", 0x09: "add", 0x0A: "slt", 0x0B: "sltu", 0x0C: "and", 0x0D: "or", 0x0E: "xor"}
CARGAS = {0x20: 0, 0x21: 1, 0x23: 2, 0x24: 4, 0x25: 5}
ALMAC = {0x28: 0, 0x29: 1, 0x2B: 2}


def unidad_control(ins, valida):
    if not valida:
        return CONTROL_NOP
    op, fn, rt = ins >> 26, ins & 0x3F, (ins >> 16) & 31
    c = Control(valida=1)
    if op == 0:
        c = replace(c, reg_write=1, reg_dst="rd", usa_rs=1, usa_rt=1)
        if fn in FUNCT_ALU:
            return replace(c, alu_op=FUNCT_ALU[fn])
        if fn in (0x00, 0x02, 0x03):
            return replace(c, usa_rs=0, alu_src_a=1, alu_src_b="shamt", alu_op={0: "sll", 2: "srl", 3: "sra"}[fn])
        if fn in (0x04, 0x06, 0x07):
            return replace(c, alu_src_a=1, alu_src_b="rs", alu_op={4: "sll", 6: "srl", 7: "sra"}[fn])
        if fn == 0x08:
            return replace(c, reg_write=0, usa_rt=0, salto_reg=1)
        if fn == 0x09:
            return replace(c, usa_rt=0, salto_reg=1, enlace=1)
        if fn == 0x0C:
            return replace(c, reg_write=0, usa_rs=0, usa_rt=0, syscall=1)
        if fn == 0x10:
            return replace(c, usa_rs=0, usa_rt=0, lee_hilo="hi")
        if fn == 0x12:
            return replace(c, usa_rs=0, usa_rt=0, lee_hilo="lo")
        if fn in (0x18, 0x19, 0x1A, 0x1B):
            return replace(c, reg_write=0, op_hilo={0x18: "mult", 0x19: "multu", 0x1A: "div", 0x1B: "divu"}[fn])
        return replace(c, reg_write=0)
    if op == 0x1C:
        return replace(c, reg_write=1, reg_dst="rd", usa_rs=1, usa_rt=1, alu_op="mul")
    if op in I_ALU:
        return replace(c, reg_write=1, usa_rs=1, alu_src_b="inm", alu_op=I_ALU[op])
    if op == 0x0F:
        return replace(c, reg_write=1, alu_src_b="inm", alu_op="pasa_b")
    if op in CARGAS:
        return replace(c, reg_write=1, mem_read=1, mem_to_reg=1, usa_rs=1, alu_src_b="inm", tam_mem=CARGAS[op])
    if op in ALMAC:
        return replace(c, mem_write=1, usa_rs=1, usa_rt=1, alu_src_b="inm", tam_mem=ALMAC[op])
    if op in (4, 5):
        return replace(c, salto_cond=1, tipo_salto="beq" if op == 4 else "bne", usa_rs=1, usa_rt=1)
    if op in (6, 7):
        return replace(c, salto_cond=1, tipo_salto="blez" if op == 6 else "bgtz", usa_rs=1)
    if op == 1:
        return replace(c, salto_cond=1, tipo_salto="bgez" if rt & 1 else "bltz", usa_rs=1)
    if op == 2:
        return replace(c, salto=1)
    if op == 3:
        return replace(c, salto=1, reg_write=1, enlace=1, reg_dst="ra")
    return c


def inmediato(ins):
    op, imm = ins >> 26, ins & 0xFFFF
    if op in (0x0C, 0x0D, 0x0E):
        return imm
    if op == 0x0F:
        return w(imm << 16)
    return sext(imm, 16)


def alu(a, b, op):
    ua, ub, sh = a & 0xFFFFFFFF, b & 0xFFFFFFFF, b & 31
    return w({"add": lambda: a + b, "sub": lambda: a - b, "and": lambda: a & b, "or": lambda: a | b,
              "xor": lambda: a ^ b, "nor": lambda: ~(a | b), "slt": lambda: int(a < b),
              "sltu": lambda: int(ua < ub), "sll": lambda: ua << sh, "srl": lambda: ua >> sh,
              "sra": lambda: a >> sh, "mul": lambda: a * b, "pasa_b": lambda: b}[op]())


class ModeloSegmentadoMips:
    leer_mem = ModeloSegmentado.leer_mem
    escribir_mem = ModeloSegmentado.escribir_mem

    def __init__(self, imagen, max_ciclos=50_000_000):
        self.rom, self.base = imagen.texto, imagen.base_texto
        self.ram = ram_inicial(imagen)
        self.regs = [0] * 32
        self.regs[29] = w(imagen.base_datos + RAM_BYTES)
        self.max_ciclos = max_ciclos
        self.pc = imagen.entrada
        self.fetch_detenido = self.fin = 0
        self.hi = self.lo = 0
        self.if_id = dict(pc=0, instr=NOP, valida=0)
        self.id_ex = dict(pc=0, d1=0, d2=0, imm=0, rs=0, rt=0, rd=0, shamt=0, ctl=CONTROL_NOP)
        self.ex_mem = dict(res=0, dato=0, rd=0, ctl=CONTROL_NOP)
        self.mem_wb = dict(dmem=0, res=0, rd=0, ctl=CONTROL_NOP)
        self.ciclos = self.instrucciones = self.burbujas_riesgo = self.saltos_tomados = 0

    def ciclo(self):
        if_id, id_ex, ex_mem, mem_wb = self.if_id, self.id_ex, self.ex_mem, self.mem_wb
        k = (self.pc - self.base) >> 2
        instr_if = self.rom[k] if 0 <= k < len(self.rom) and self.pc >= self.base else NOP
        pc_mas4 = w(self.pc + 4)
        ins = if_id["instr"]
        rs, rt = (ins >> 21) & 31, (ins >> 16) & 31
        ctl = unidad_control(ins, if_id["valida"])
        rd = {"rd": (ins >> 11) & 31, "ra": 31, "rt": rt}[ctl.reg_dst]
        imm = inmediato(ins)
        wctl = mem_wb["ctl"]
        wb_dato = mem_wb["dmem"] if wctl.mem_to_reg else mem_wb["res"]
        wb_we = wctl.reg_write and not self.fin
        leer = lambda r: 0 if r == 0 else (wb_dato if wb_we and mem_wb["rd"] == r else self.regs[r])
        d1, d2 = leer(rs), leer(rt)
        es_salto = ctl.salto_cond or ctl.salto_reg
        e_rd, m_rd = id_ex["rd"], ex_mem["rd"]
        dep_ex = e_rd != 0 and ((ctl.usa_rs and e_rd == rs) or (ctl.usa_rt and e_rd == rt))
        dep_mem = m_rd != 0 and ((ctl.usa_rs and m_rd == rs) or (ctl.usa_rt and m_rd == rt))
        detener = (id_ex["ctl"].mem_read and dep_ex) or (es_salto and id_ex["ctl"].reg_write and dep_ex) or \
                  (es_salto and ex_mem["ctl"].mem_read and dep_mem)
        mctl = ex_mem["ctl"]
        fwd = lambda r, d: ex_mem["res"] if (mctl.reg_write and not mctl.mem_read and m_rd != 0 and m_rd == r) else d
        v1, v2 = fwd(rs, d1), fwd(rt, d2)
        cond = {"beq": v1 == v2, "bne": v1 != v2, "blez": v1 <= 0, "bgtz": v1 > 0,
                "bltz": v1 < 0, "bgez": v1 >= 0}[ctl.tipo_salto]
        if ctl.salto_reg:
            destino = v1
        elif ctl.salto:
            destino = w((if_id["pc"] & 0xF0000000) | ((ins & 0x3FFFFFF) << 2))
        else:
            destino = w(if_id["pc"] + (imm << 2))
        tomar = not detener and (ctl.salto or ctl.salto_reg or (ctl.salto_cond and cond))
        # EX
        ectl = id_ex["ctl"]

        def adelantar(r, d):
            if mctl.reg_write and m_rd != 0 and m_rd == r:
                return ex_mem["res"]
            if wctl.reg_write and mem_wb["rd"] != 0 and mem_wb["rd"] == r:
                return wb_dato
            return d

        fa, fb = adelantar(id_ex["rs"], id_ex["d1"]), adelantar(id_ex["rt"], id_ex["d2"])
        op_a = fb if ectl.alu_src_a else fa
        op_b = {"inm": id_ex["imm"], "shamt": id_ex["shamt"], "rs": fa, "rt": fb}[ectl.alu_src_b]
        if ectl.enlace:
            ex_res = id_ex["pc"]
        elif ectl.lee_hilo == "lo":
            ex_res = self.lo
        elif ectl.lee_hilo == "hi":
            ex_res = self.hi
        else:
            ex_res = alu(op_a, op_b, ectl.alu_op)
        dmem = self.leer_mem(ex_mem["res"], mctl.tam_mem) if mctl.mem_read else 0

        # ---------- flanco ----------
        if wb_we and mem_wb["rd"] != 0:
            self.regs[mem_wb["rd"]] = wb_dato
        if mctl.mem_write:
            self.escribir_mem(ex_mem["res"], mctl.tam_mem, ex_mem["dato"])
        if wctl.valida and not self.fin:
            self.instrucciones += 1
        self.burbujas_riesgo += bool(detener)
        self.saltos_tomados += bool(tomar)
        if not detener:
            if tomar:
                self.pc = destino
            elif not self.fetch_detenido and not ctl.syscall:
                self.pc = pc_mas4
            if tomar or ctl.syscall or self.fetch_detenido:
                self.if_id = dict(pc=if_id["pc"], instr=NOP, valida=0)
            else:
                self.if_id = dict(pc=pc_mas4, instr=instr_if, valida=1)
            if ctl.syscall:
                self.fetch_detenido = 1
        if detener:
            nctl, nrd = CONTROL_NOP, 0
        else:
            nctl, nrd = ctl, (rd if ctl.reg_write else 0)
        self.id_ex = dict(pc=if_id["pc"], d1=d1, d2=d2, imm=imm, rs=rs, rt=rt, rd=nrd,
                          shamt=(ins >> 6) & 31, ctl=nctl)
        if ectl.op_hilo in ("mult", "multu"):
            p = fa * fb if ectl.op_hilo == "mult" else (fa & 0xFFFFFFFF) * (fb & 0xFFFFFFFF)
            self.hi, self.lo = w(p >> 32), w(p)
        elif ectl.op_hilo in ("div", "divu"):
            x, y = (fa, fb) if ectl.op_hilo == "div" else (fa & 0xFFFFFFFF, fb & 0xFFFFFFFF)
            if y == 0:
                self.hi, self.lo = w(fa), -1
            elif ectl.op_hilo == "div" and x == -(1 << 31) and y == -1:
                self.hi, self.lo = 0, x
            else:
                q = abs(x) // abs(y)
                q = q if (x >= 0) == (y >= 0) else -q
                self.lo, self.hi = w(q), w(x - q * y)
        self.ex_mem = dict(res=ex_res, dato=fb, rd=id_ex["rd"], ctl=ectl)
        self.mem_wb = dict(dmem=dmem, res=ex_mem["res"], rd=m_rd, ctl=mctl)
        if wctl.syscall:
            self.fin = 1

    def ejecutar(self):
        while not self.fin:
            self.ciclos += 1
            if self.ciclos > self.max_ciclos:
                raise RuntimeError("el programa no terminó")
            self.ciclo()
        return self.regs[4]
