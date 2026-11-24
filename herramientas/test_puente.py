"""Prueba py/puente.py usando el compilador tal como queda empaquetado en data/compilador.json."""
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

AQUI = os.path.dirname(os.path.abspath(__file__))
WEB = os.path.abspath(os.path.join(AQUI, ".."))
RAIZ = os.path.abspath(os.path.join(WEB, ".."))
DESTINOS = ("riscv", "arm", "mips")


def _ejemplo(nombre):
    with open(os.path.join(WEB, "data", "ejemplos.json"), encoding="utf-8") as f:
        return json.load(f)[nombre]


def _compilar_original(codigo, destino):
    """Compila con el compilador original (en otro proceso, para no mezclar módulos)."""
    script = ("import json,sys; from compilador import compilar; "
              "r = compilar(sys.stdin.read(), sys.argv[1], vhdl=True); "
              "print(json.dumps({k: r[k] for k in ('ensamblador','vhdl','codigo_maquina')}))")
    salida = subprocess.run([sys.executable, "-c", script, destino], input=codigo,
                            capture_output=True, text=True, cwd=RAIZ, check=True).stdout
    return json.loads(salida)


class TestPuente(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        with open(os.path.join(WEB, "data", "compilador.json"), encoding="utf-8") as f:
            for ruta, contenido in json.load(f).items():
                destino = os.path.join(cls.tmp.name, ruta)
                os.makedirs(os.path.dirname(destino), exist_ok=True)
                with open(destino, "w", encoding="utf-8") as g:
                    g.write(contenido)
        sys.path.insert(0, cls.tmp.name)
        sys.path.insert(0, os.path.join(WEB, "py"))
        import puente
        cls.puente = puente

    @classmethod
    def tearDownClass(cls):
        sys.path.remove(cls.tmp.name)
        sys.path.remove(os.path.join(WEB, "py"))
        cls.tmp.cleanup()

    def compilar(self, codigo, destino):
        return json.loads(self.puente.compilar_json(codigo, destino))

    def test_collatz_tres_destinos(self):
        codigo = _ejemplo("collatz.c")
        for d in DESTINOS:
            with self.subTest(destino=d):
                r = self.compilar(codigo, d)
                self.assertTrue(r["ok"], r["error"])
                self.assertIsInstance(r["ms"], int)
                esperado = _compilar_original(codigo, d)
                for k in ("ensamblador", "vhdl", "codigo_maquina"):
                    self.assertEqual(r[k], esperado[k], k)

    def test_error_sintaxis(self):
        r = self.compilar("int main( { return 0; }", "riscv")
        self.assertFalse(r["ok"])
        self.assertTrue(r["error"]["fase"])
        self.assertEqual(r["error"]["linea"], 1)

    def test_excepcion_interna(self):
        with mock.patch.object(self.puente, "compilar", side_effect=AssertionError("x")):
            r = self.compilar("int main() { return 0; }", "arm")
        self.assertFalse(r["ok"])
        self.assertEqual(r["error"]["fase"], "interno")
        self.assertEqual(r["error"]["linea"], 0)
        self.assertTrue(r["error"]["mensaje"].startswith("Error interno del compilador"))
        self.assertEqual(r["destino"], "arm")

    def test_programa_pesado(self):
        r = self.compilar(_ejemplo("13_ciclo_largo.c"), "riscv")
        self.assertTrue(r["ok"], r["error"])
        self.assertGreater(len(r["vhdl"]), 500_000)


if __name__ == "__main__":
    unittest.main()
