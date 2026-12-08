"""
Pruebas de la fase 6 (ensamblador -> código máquina -> procesador VHDL): RISC-V, MIPS y ARM.

Para cada programa de pruebas/programas:
  - ensambla el RISC-V / MIPS / ARM generado y ejecuta el código máquina (sim_maquina.py)
  - lo ejecuta en el modelo ciclo a ciclo del procesador segmentado
    (modelo_segmentado*.py, espejos de procesador_{riscv,mips,arm}.vhd)
  - compara ambos con gcc
    python3 -m unittest pruebas.test_vhdl -v
"""
import glob
import os
import shutil
import unittest

from compilador import compilar
from compilador.backends import arm, mips, riscv
from compilador.ensambladores import arm as ens_arm
from compilador.ensambladores import mips as ens_mips
from compilador.ensambladores.riscv import ensamblar
from pruebas.modelo_segmentado import ModeloSegmentado
from pruebas.modelo_segmentado_arm import ModeloSegmentadoArm
from pruebas.modelo_segmentado_mips import ModeloSegmentadoMips
from pruebas.sim_maquina import SimARM32, SimMIPS32, SimRV32
from pruebas.test_programas import _esperado, compilar_tac

# arquitectura -> (backend, ensamblador, simulador de código máquina, modelo segmentado)
ARQ = {
    "riscv": (riscv, ensamblar, SimRV32, ModeloSegmentado),
    "mips": (mips, ens_mips.ensamblar, SimMIPS32, ModeloSegmentadoMips),
    "arm": (arm, ens_arm.ensamblar, SimARM32, ModeloSegmentadoArm),
}

PROGRAMAS = sorted(glob.glob(os.path.join(os.path.dirname(__file__), "programas", "*.c")))


class TestVHDL(unittest.TestCase):
    def test_codificaciones_riscv(self):
        ref = {"addi x1, x0, 5": 0x00500093, "add x3, x1, x2": 0x002081B3, "sw x2, 8(x1)": 0x0020A423,
               "lw x5, -12(x8)": 0xFF442283, "lui x5, 0x10010": 0x100102B7, "sub x3, x1, x2": 0x402081B3,
               "srai x5, x6, 24": 0x41835293, "mul x5, x6, x7": 0x027302B3, "ecall": 0x00000073}
        for src, esperado in ref.items():
            with self.subTest(src=src):
                self.assertEqual(ensamblar(".text\n" + src).texto[0], esperado)

    def test_codificaciones_mips(self):
        ref = {"addu $t0, $t1, $t2": 0x012A4021, "addiu $sp, $sp, -8": 0x27BDFFF8,
               "sw $ra, 4($sp)": 0xAFBF0004, "lui $t9, 0x1001": 0x3C191001, "sll $t0, $t1, 24": 0x00094600,
               "mul $t0, $t1, $t2": 0x712A4002, "div $t1, $t2": 0x012A001A, "jr $ra": 0x03E00008}
        for src, esperado in ref.items():
            with self.subTest(src=src):
                self.assertEqual(ens_mips.ensamblar(".text\n" + src).texto[0], esperado)

    def test_codificaciones_arm(self):
        ref = {"mov r0, #5": 0xE3A00005, "add r0, r1, r2": 0xE0810002, "str lr, [sp, #4]": 0xE58DE004,
               "ldr r1, [fp, #-4]": 0xE51B1004, "ldrsb r0, [fp, #-5]": 0xE15B00D5, "mul r0, r1, r2": 0xE0000291,
               "movlt r0, #1": 0xB3A00001, "bx lr": 0xE12FFF1E, "lsl r0, r1, r2": 0xE1A00211,
               "lsls r0, r0, #1": 0xE1B00080, "subhs r3, r3, r1": 0x20433001, "sxtb r0, r1": 0xE6AF0071,
               "movw r0, #0x1234": 0xE3010234, "movt r0, #0x1001": 0xE3410001, "svc #0": 0xEF000000}
        for src, esperado in ref.items():
            with self.subTest(src=src):
                self.assertEqual(ens_arm.ensamblar(".text\n" + src).texto[0], esperado)

    def test_genera_vhdl(self):
        # Sin importar la arquitectura elegida, el VHDL es el procesador segmentado RISC-V
        ref = compilar("int main() { return 42; }", "riscv", vhdl=True)["vhdl"]
        for arq in ("riscv", "mips", "arm"):
            with self.subTest(arq=arq):
                r = compilar("int main() { return 42; }", arq, vhdl=True)
                self.assertTrue(r["ok"])
                self.assertIn("package programa_pkg is", r["vhdl"])
                self.assertIn("entity procesador_riscv is", r["vhdl"])
                self.assertIn("entity tb_procesador_riscv is", r["vhdl"])
                self.assertIn("entity unidad_adelantamiento is", r["vhdl"])
                self.assertIn("entity unidad_riesgos is", r["vhdl"])
                self.assertNotIn("procesador_mips", r["vhdl"])
                self.assertNotIn("procesador_arm", r["vhdl"])
                self.assertEqual(r["vhdl"], ref)

    def test_vhdl_rechaza_otro_ensamblador(self):
        from compilador.backends import vhdl
        from compilador.errores import ErrorCompilacion
        with self.assertRaises(ErrorCompilacion):
            vhdl.generar(".text\nsyscall", "mips")

    def test_arm_push_pop_rechazados(self):
        from compilador.errores import ErrorCompilacion
        with self.assertRaises(ErrorCompilacion) as ctx:
            ens_arm.ensamblar(".text\npush {fp, lr}")
        self.assertIn("no está soportado", ctx.exception.mensaje)


def _crear(ruta, arq, modo):
    def prueba(self):
        backend, ens, sim_maquina, modelo = ARQ[arq]
        img = ens(backend.generar(compilar_tac(ruta)))
        sim = sim_maquina(img) if modo == "maquina" else modelo(img)
        self.assertEqual(sim.ejecutar() & 0xFF, _esperado(ruta))
    return prueba


if shutil.which("gcc"):
    for _r in PROGRAMAS:
        _b = os.path.splitext(os.path.basename(_r))[0]
        for _arq in ARQ:
            setattr(TestVHDL, f"test_{_b}_{_arq}_codigo_maquina", _crear(_r, _arq, "maquina"))
        # El único procesador segmentado que se genera en VHDL es el RISC-V
        setattr(TestVHDL, f"test_{_b}_riscv_segmentado", _crear(_r, "riscv", "segmentado"))

if __name__ == "__main__":
    unittest.main()
