"""
Pruebas de extremo a extremo de las fases 1-4.

Para cada programa en pruebas/programas/*.c:
  1. Lo compila con gcc y lo ejecuta (resultado de referencia = código de salida).
  2. Lo pasa por nuestro compilador hasta TAC y lo ejecuta con el intérprete.
  3. Genera RISC-V, ARM y MIPS y ejecuta cada uno en el simulador de pruebas.
  4. Compara todos los resultados con el de gcc.

Ejecutar desde Proyecto_Arq:
    python3 -m unittest pruebas.test_programas -v
"""
import glob
import os
import shutil
import subprocess
import tempfile
import unittest

from compilador.intermedio import generar_tac
from compilador.lexer import tokenize
from compilador.parser import parse
from compilador.semantico import analizar
from compilador.backends import arm, mips, riscv
from pruebas.interprete_tac import Interprete
from pruebas.simulador import ejecutar

BACKENDS = {"riscv": riscv, "arm": arm, "mips": mips}

DIR = os.path.join(os.path.dirname(__file__), "programas")
PROGRAMAS = sorted(glob.glob(os.path.join(DIR, "*.c")))


def resultado_gcc(ruta):
    with tempfile.TemporaryDirectory() as tmp:
        exe = os.path.join(tmp, "a.out")
        subprocess.run(["gcc", "-w", "-O0", "-o", exe, ruta], check=True)
        return subprocess.run([exe]).returncode


def compilar_tac(ruta):
    with open(ruta, encoding="utf-8") as f:
        return generar_tac(analizar(parse(tokenize(f.read()))))


def resultado_tac(ruta):
    return Interprete(compilar_tac(ruta)).ejecutar() & 0xFF


def resultado_backend(ruta, destino):
    asm = BACKENDS[destino].generar(compilar_tac(ruta))
    return ejecutar(asm, destino) & 0xFF


class TestProgramas(unittest.TestCase):
    pass


_cache_gcc = {}


def _esperado(ruta):
    if ruta not in _cache_gcc:
        _cache_gcc[ruta] = resultado_gcc(ruta)
    return _cache_gcc[ruta]


def _crear_prueba(ruta, destino):
    def prueba(self):
        if destino == "tac":
            obtenido = resultado_tac(ruta)
        else:
            obtenido = resultado_backend(ruta, destino)
        self.assertEqual(obtenido, _esperado(ruta))
    return prueba


if shutil.which("gcc"):
    for _ruta in PROGRAMAS:
        _base = os.path.splitext(os.path.basename(_ruta))[0]
        for _destino in ("tac", "riscv", "arm", "mips"):
            setattr(TestProgramas, f"test_{_base}_{_destino}", _crear_prueba(_ruta, _destino))

if __name__ == "__main__":
    unittest.main()
