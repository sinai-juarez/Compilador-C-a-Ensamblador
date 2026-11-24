import os
import sys
import unittest

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
RAIZ = os.path.abspath(os.path.join(AQUI, "..", ".."))  # Proyecto_Arq

from empaquetar import empaquetar_compilador, empaquetar_ejemplos  # noqa: E402


class TestEmpaquetar(unittest.TestCase):
    def test_compilador_contiene_py_y_vhd(self):
        p = empaquetar_compilador(RAIZ)
        self.assertEqual(sum(k.endswith(".py") for k in p), 19)
        self.assertEqual(sum(k.endswith(".vhd") for k in p), 33)
        self.assertIn("compilador/__init__.py", p)
        self.assertIn("compilador/vhdl/riscv/alu.vhd", p)
        self.assertFalse(any("__pycache__" in k for k in p))

    def test_ejemplos(self):
        e = empaquetar_ejemplos(RAIZ)
        self.assertEqual(len(e), 18)
        self.assertIn(list(e)[0], ("collatz.c", "prueba1.c"))
        self.assertIn("13_ciclo_largo.c", e)

    def test_contenido_identico(self):
        p = empaquetar_compilador(RAIZ)
        with open(os.path.join(RAIZ, "compilador", "lexer.py"), encoding="utf-8") as f:
            self.assertEqual(p["compilador/lexer.py"], f.read())


if __name__ == "__main__":
    unittest.main()
