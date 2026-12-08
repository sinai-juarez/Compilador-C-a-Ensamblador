"""
Pruebas del lexer. Ejecutar desde Proyecto_Arq con:
    python3 -m unittest pruebas.test_lexer -v
"""
import unittest

from compilador.errores import ErrorCompilacion
from compilador.lexer import tokenize


def tipos_valores(codigo):
    return [(t.tipo, t.valor) for t in tokenize(codigo)]


class TestLexer(unittest.TestCase):
    def test_declaracion(self):
        self.assertEqual(tipos_valores("int x = 10;"), [
            ("KW", "int"), ("ID", "x"), ("OP", "="), ("NUM", 10), ("OP", ";"), ("EOF", None),
        ])

    def test_operador_doble(self):
        self.assertEqual(tipos_valores("a<=b")[1], ("OP", "<="))

    def test_identificador_parecido_a_palabra_reservada(self):
        self.assertEqual(tipos_valores("while1")[0], ("ID", "while1"))

    def test_comentarios_y_lineas(self):
        toks = tokenize("/* linea 1\n linea 2 */\nint x; // fin")
        self.assertEqual(toks[0].valor, "int")
        self.assertEqual(toks[0].linea, 3)

    def test_caracter_invalido(self):
        with self.assertRaises(ErrorCompilacion) as ctx:
            tokenize("int x = 5 @ 3;")
        self.assertEqual(ctx.exception.linea, 1)


if __name__ == "__main__":
    unittest.main()
