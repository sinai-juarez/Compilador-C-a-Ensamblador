"""
Modelo ciclo a ciclo del procesador ARM segmentado (espejo de procesador_arm.vhd).

Misma lógica que el VHDL: decodificador con puertos A/B, barrel shifter,
ejecución condicional en EX (las instrucciones que no cumplen se anulan),
banderas escritas en EX y adelantadas a ID para los saltos, saltos en ID
con IF.Flush, unidad de riesgos (load-use y bx), fin por svc (resultado = r0).
"""
from dataclasses import dataclass, replace

from pruebas.modelo_segmentado import ModeloSegmentado
from pruebas.sim_maquina import (RAM_BYTES, arm_alu, arm_condicion, arm_desplazador,
                                 ram_inicial, w)

NOP = 0xE1A00000


@dataclass(frozen=True)
class Control:
    valida: int = 0
    cond: int = 14
    reg_write: int = 0
    mem_to_reg: int = 0
    mem_read: int = 0
    mem_write: int = 0
    tam_mem: int = 2
    alu_op: int = 13            # 0..15 opcodes ARM; 16 mul, 17 movt, 18 sxtb
    src_b_inm: int = 0
    inm_rotado: int = 0
    desp_tipo: int = 0
    desp_por_reg: int = 0
    fija_banderas: int = 0
    enlace: int = 0
    salto: int = 0
    salto_reg: int = 0
    usa_ra: int = 0
    usa_rb: int = 0
    svc: int = 0


CONTROL_NOP = Control()


def unidad_control(ins, valida):
    """Devuelve (control, ra, rb, rd, inm, desp), igual que unidad_control.vhd."""
    c = Control(valida=1, cond=ins >> 28, desp_tipo=(ins >> 5) & 3)
    ra, rb, rd = (ins >> 16) & 15, ins & 15, (ins >> 12) & 15
    inm, desp = 0, (ins >> 7) & 31
    opcode, i_bit, s_bit, u_bit = (ins >> 21) & 15, (ins >> 25) & 1, (ins >> 20) & 1, (ins >> 23) & 1
    clase = (ins >> 25) & 7
    if (ins >> 24) & 15 == 15:
        c = replace(c, svc=1)
    elif clase == 5:
        c = replace(c, salto=1)
        if ins & 0x01000000:
            c, rd = replace(c, reg_write=1, enlace=1), 14
    elif (ins >> 4) & 0xFFFFFF == 0x12FFF1:
        c = replace(c, salto_reg=1, usa_rb=1)
    elif (ins >> 20) & 0xFF in (0x30, 0x34):
        inm = ((ins >> 16) & 15) << 12 | (ins & 0xFFF)
        c, desp = replace(c, reg_write=1, src_b_inm=1, desp_tipo=0), 0
        if ins & 0x00400000:
            c, rb = replace(c, alu_op=17, src_b_inm=0, usa_rb=1), rd
        else:
            c = replace(c, alu_op=13)
    elif (ins >> 16) & 0xFFF == 0x6AF and (ins >> 4) & 0xFF == 0x07:
        c, desp = replace(c, reg_write=1, usa_rb=1, alu_op=18, desp_tipo=0), 0
    elif (ins >> 22) & 0x3F == 0 and (ins >> 4) & 15 == 9:
        c = replace(c, reg_write=1, alu_op=16, fija_banderas=s_bit, usa_ra=1, usa_rb=1, desp_tipo=0)
        ra, rd, desp = (ins >> 8) & 15, (ins >> 16) & 15, 0
    elif clase == 0 and ins & 0x90 == 0x90:
        c, desp = replace(c, usa_ra=1, desp_tipo=0, alu_op=4 if u_bit else 2), 0
        if ins & 0x00400000:
            c, inm = replace(c, src_b_inm=1), ((ins >> 8) & 15) << 4 | (ins & 15)
        else:
            c = replace(c, usa_rb=1)
        if s_bit:   # L
            sh = (ins >> 5) & 3
            c = replace(c, reg_write=1, mem_read=1, mem_to_reg=1, tam_mem={2: 0, 3: 1}.get(sh, 5))
        else:
            c, rb = replace(c, mem_write=1, tam_mem=1, usa_rb=1), rd
    elif (ins >> 26) & 3 == 1:
        c = replace(c, usa_ra=1, alu_op=4 if u_bit else 2)
        if not i_bit:
            c, inm = replace(c, src_b_inm=1), ins & 0xFFF
        else:
            c = replace(c, usa_rb=1)
        B = (ins >> 22) & 1
        if s_bit:
            c = replace(c, reg_write=1, mem_read=1, mem_to_reg=1, tam_mem=4 if B else 2)
        else:
            c, rb = replace(c, mem_write=1, tam_mem=0 if B else 2, usa_rb=1), rd
    elif (ins >> 26) & 3 == 0:
        c = replace(c, alu_op=opcode, fija_banderas=s_bit, reg_write=0 if opcode >> 2 == 2 else 1,
                    usa_ra=0 if opcode in (13, 15) else 1)
        if i_bit:
            rot = 2 * ((ins >> 8) & 15)
            imm8 = ins & 0xFF
            inm = ((imm8 >> rot) | (imm8 << (32 - rot))) & 0xFFFFFFFF if rot else imm8
            c = replace(c, src_b_inm=1, inm_rotado=int(rot != 0))
        else:
            c = replace(c, usa_rb=1)
            if ins & 0x10:
                c, ra = replace(c, desp_por_reg=1, usa_ra=1), (ins >> 8) & 15
    if not valida:
        c = CONTROL_NOP
    return c, ra, rb, rd, inm, desp


def alu_ext(op, a, b, inm, c_in, c_desp, v_in):
    if op == 16:
        r = (a * b) & 0xFFFFFFFF
        return r, bool(r >> 31), r == 0, c_in, v_in
    if op == 17:
        r = ((inm & 0xFFFF) << 16) | (b & 0xFFFF)
        return r, bool(r >> 31), r == 0, c_desp, v_in
    if op == 18:
        r = w(((b & 0xFF) ^ 0x80) - 0x80) & 0xFFFFFFFF
        return r, bool(r >> 31), r == 0, c_desp, v_in
    return arm_alu(op, a, b, c_in, c_desp, v_in)


class ModeloSegmentadoArm:
    leer_mem = ModeloSegmentado.leer_mem
    escribir_mem = ModeloSegmentado.escribir_mem

    def __init__(self, imagen, max_ciclos=50_000_000):
        self.rom, self.base = imagen.texto, imagen.base_texto
        self.ram = ram_inicial(imagen)
        self.regs = [0] * 16
        self.regs[13] = w(imagen.base_datos + RAM_BYTES)
        self.max_ciclos = max_ciclos
        self.pc = imagen.entrada
        self.fetch_detenido = self.fin = 0
        self.flags = (False, False, False, False)
        self.if_id = dict(pc=0, instr=NOP, valida=0)
        self.id_ex = dict(pc=0, va=0, vb=0, inm=0, ra=0, rb=0, rd=0, desp=0, ctl=CONTROL_NOP)
        self.ex_mem = dict(res=0, dato=0, rd=0, ctl=CONTROL_NOP)
        self.mem_wb = dict(dmem=0, res=0, rd=0, ctl=CONTROL_NOP)
        self.ciclos = self.instrucciones = self.burbujas_riesgo = self.saltos_tomados = 0

    def ciclo(self):
        if_id, id_ex, ex_mem, mem_wb = self.if_id, self.id_ex, self.ex_mem, self.mem_wb
        k = (self.pc - self.base) >> 2
        instr_if = self.rom[k] if 0 <= k < len(self.rom) and self.pc >= self.base else NOP
        ins = if_id["instr"]
        ctl, ra, rb, rd, inm, desp = unidad_control(ins, if_id["valida"])
        wctl, mctl, ectl = mem_wb["ctl"], ex_mem["ctl"], id_ex["ctl"]
        wb_dato = mem_wb["dmem"] if wctl.mem_to_reg else mem_wb["res"]
        wb_we = wctl.reg_write and not self.fin
        leer = lambda r: wb_dato if (wb_we and mem_wb["rd"] == r) else self.regs[r]
        pc8 = w(if_id["pc"] + 8)
        va = pc8 if ra == 15 else leer(ra)
        vb = pc8 if rb == 15 else leer(rb)
        # riesgos
        e_rd, m_rd = id_ex["rd"], ex_mem["rd"]
        dep_ex = ectl.reg_write and ((ctl.usa_ra and e_rd == ra) or (ctl.usa_rb and e_rd == rb))
        dep_mem = mctl.reg_write and ((ctl.usa_ra and m_rd == ra) or (ctl.usa_rb and m_rd == rb))
        detener = (ectl.mem_read and dep_ex) or (ctl.salto_reg and dep_ex) or \
                  (ctl.salto_reg and mctl.mem_read and dep_mem)
        vb_salto = ex_mem["res"] if (mctl.reg_write and not mctl.mem_read and m_rd == rb) else vb
        # EX (se calcula antes porque ID necesita sus banderas)
        n, z, cf, v = self.flags

        def adelantar(r, d):
            if mctl.reg_write and m_rd == r:
                return ex_mem["res"]
            if wctl.reg_write and mem_wb["rd"] == r:
                return wb_dato
            return d

        fa, fb = adelantar(id_ex["ra"], id_ex["va"]), adelantar(id_ex["rb"], id_ex["vb"])
        cant = (fa & 0xFF) if ectl.desp_por_reg else id_ex["desp"]
        desplazado, c_desp = arm_desplazador(fb, ectl.desp_tipo, cant, cf, bool(ectl.desp_por_reg))
        op_b = id_ex["inm"] if ectl.src_b_inm else desplazado
        if ectl.src_b_inm:
            c_op2 = bool(id_ex["inm"] >> 31) if ectl.inm_rotado else cf
        else:
            c_op2 = c_desp
        res, en, ez, ec, ev = alu_ext(ectl.alu_op, fa, op_b, id_ex["inm"], cf, c_op2, v)
        ex_cumple = arm_condicion(ectl.cond, n, z, cf, v)
        ex_fija = ectl.fija_banderas and ectl.valida and ex_cumple
        ex_res = w(id_ex["pc"] + 4) if ectl.enlace else w(res)
        ex_ctl = ectl if ex_cumple else replace(ectl, reg_write=0, mem_read=0, mem_write=0, mem_to_reg=0)
        # ID: banderas adelantadas y salto
        fid = (en, ez, ec, ev) if ex_fija else self.flags
        id_cumple = arm_condicion(ctl.cond, *fid)
        es_salto = ctl.salto or ctl.salto_reg
        tomar = not detener and es_salto and id_cumple
        if ctl.salto_reg:
            destino = vb_salto & ~1
        else:
            off = ins & 0xFFFFFF
            off = (off - (1 << 24) if off >> 23 else off) << 2
            destino = w(pc8 + off)
        # MEM
        dmem = self.leer_mem(ex_mem["res"], mctl.tam_mem) if mctl.mem_read else 0

        # ---------- flanco ----------
        if wb_we:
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
            elif not self.fetch_detenido and not ctl.svc:
                self.pc = w(self.pc + 4)
            if tomar or ctl.svc or self.fetch_detenido:
                self.if_id = dict(pc=if_id["pc"], instr=NOP, valida=0)
            else:
                self.if_id = dict(pc=self._pc_ciclo, instr=instr_if, valida=1)
            if ctl.svc:
                self.fetch_detenido = 1
        c_id = ctl
        if es_salto:
            c_id = replace(ctl, reg_write=int(bool(ctl.reg_write and id_cumple)), cond=14)
        self.id_ex = dict(pc=if_id["pc"], va=va, vb=vb, inm=inm, ra=ra, rb=rb, rd=rd, desp=desp,
                          ctl=CONTROL_NOP if detener else c_id)
        if ex_fija:
            self.flags = (en, ez, ec, ev)
        self.ex_mem = dict(res=ex_res, dato=fb, rd=id_ex["rd"], ctl=ex_ctl)
        self.mem_wb = dict(dmem=dmem, res=ex_mem["res"], rd=m_rd, ctl=mctl)
        if wctl.svc:
            self.fin = 1

    def ejecutar(self):
        while not self.fin:
            self.ciclos += 1
            if self.ciclos > self.max_ciclos:
                raise RuntimeError("el programa no terminó")
            self._pc_ciclo = self.pc
            self.ciclo()
        return w(self.regs[0])
