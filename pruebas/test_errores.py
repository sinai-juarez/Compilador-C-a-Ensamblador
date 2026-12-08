"""
Pruebas de que los programas incorrectos se rechazan en la fase correcta.
    python3 -m unittest pruebas.test_errores -v
"""
import unittest

from compilador import compilar

CASOS = [
    # (código, fase esperada, texto que debe aparecer en el mensaje)
    ("int main() { return 1 @ 2; }", "Léxico", "carácter inesperado"),
    ("int main() { /* sin cerrar ", "Léxico", "sin cerrar"),
    ("int main() { int x = 3 return x; }", "Sintáctico", "se esperaba ';'"),
    ("int main() { if (1) { }", "Sintáctico", "falta '}'"),
    ("int main() { else x; }", "Sintáctico", "'else' sin"),
    ("int main() { return y; }", "Semántico", "no ha sido declarado"),
    ("int main() { int x; int x; return 0; }", "Semántico", "ya fue declarado"),
    ("int f(int a){return a;} int main(){ return f(1,2); }", "Semántico", "espera 1 argumento"),
    ("int main() { break; }", "Semántico", "fuera de un ciclo"),
    ("int main() { 5 = 3; }", "Semántico", "no es asignable"),
    ("void f(){} int main(){ int x = f(); return x; }", "Semántico", "void no tiene valor"),
    ("void f(){ return 3; } int main(){ return 0; }", "Semántico", "no puede devolver"),
    ("int main() { int a[2]; a = 0; }", "Semántico", "no es asignable"),
    ("int main() { return g(); }", "Semántico", "no ha sido declarada"),
    ("int g(); int main() { return g(); }", "Semántico", "nunca se define"),
    ("int main() { int a[3] = {1,2,3,4}; return 0; }", "Semántico", "demasiados elementos"),
]


class TestErrores(unittest.TestCase):
    def test_casos(self):
        for codigo, fase, texto in CASOS:
            with self.subTest(codigo=codigo):
                r = compilar(codigo)
                self.assertFalse(r["ok"])
                self.assertEqual(r["error"]["fase"], fase)
                self.assertIn(texto, r["error"]["mensaje"])

    def test_programa_correcto(self):
        r = compilar("int main() { return 0; }", "mips")
        self.assertTrue(r["ok"])
        self.assertIn("jal main", r["ensamblador"])

    def test_mas_de_4_parametros_en_arm(self):
        codigo = "int f(int a,int b,int c,int d,int e){return e;} int main(){return f(1,2,3,4,5);}"
        self.assertTrue(compilar(codigo, "riscv")["ok"])     # RISC-V admite 8
        r = compilar(codigo, "arm")
        self.assertFalse(r["ok"])
        self.assertIn("admite hasta 4", r["error"]["mensaje"])


if __name__ == "__main__":
    unittest.main()
