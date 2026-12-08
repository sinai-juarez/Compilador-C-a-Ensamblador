"""
Simulación REAL del VHDL generado con GHDL (se salta si GHDL no está instalado).

Para cada programa de pruebas/programas, en el procesador segmentado RISC-V
(el único para el que se genera VHDL):
  1. compila C -> ensamblador -> código máquina -> VHDL
  2. analiza, elabora y simula el testbench con GHDL
  3. compara el resultado con gcc y el número de instrucciones con el modelo en Python

    python3 -m unittest pruebas.test_ghdl -v
"""
import glob
import os
import re
import shutil
import subprocess
import tempfile
import unittest

from compilador.backends import vhdl
from pruebas.test_programas import _esperado, compilar_tac
from pruebas.test_vhdl import ARQ

PROGRAMAS = sorted(glob.glob(os.path.join(os.path.dirname(__file__), "programas", "*.c")))
GHDL = shutil.which("ghdl")


def simular_ghdl(codigo_vhdl, arq):
    """Devuelve (resultado, ciclos, instrucciones) del testbench."""
    with tempfile.TemporaryDirectory() as tmp:
        archivo = os.path.join(tmp, f"programa_{arq}.vhd")
        with open(archivo, "w", encoding="utf-8") as f:
            f.write(codigo_vhdl)
        for paso in (["-a", "--std=08", archivo], ["-e", "--std=08", f"tb_procesador_{arq}"],
                     ["-r", "--std=08", f"tb_procesador_{arq}"]):
            p = subprocess.run([GHDL] + paso, cwd=tmp, capture_output=True, text=True, timeout=900)
            if p.returncode != 0:
                raise AssertionError(f"ghdl {paso[0]} falló:\n{p.stdout}{p.stderr}")
        salida = p.stdout + p.stderr
    m = re.search(r"Resultado \(\S+\) = (-?\d+)", salida)
    c = re.search(r"Ciclos = (\d+), instrucciones = (\d+)", salida)
    if not m or not c:
        raise AssertionError(f"el testbench no reportó resultado:\n{salida[-2000:]}")
    if "metavalue" in salida:
        raise AssertionError("hay señales sin inicializar (metavalue)")
    return int(m.group(1)), int(c.group(1)), int(c.group(2))


@unittest.skipUnless(GHDL, "GHDL no está instalado (sudo apt install ghdl)")
class TestGHDL(unittest.TestCase):
    pass


def _crear(ruta, arq):
    def prueba(self):
        backend, ensamblar, _, modelo = ARQ[arq]
        asm = backend.generar(compilar_tac(ruta))
        resultado, ciclos, instrucciones = simular_ghdl(vhdl.generar(asm, arq), arq)
        self.assertEqual(resultado & 0xFF, _esperado(ruta), "resultado distinto de gcc")
        m = modelo(ensamblar(asm))
        m.ejecutar()
        self.assertEqual(instrucciones, m.instrucciones, "instrucciones distintas del modelo")
    return prueba


if shutil.which("gcc"):
    for _r in PROGRAMAS:
        _b = os.path.splitext(os.path.basename(_r))[0]
        setattr(TestGHDL, f"test_{_b}_riscv", _crear(_r, "riscv"))

if __name__ == "__main__":
    unittest.main()
