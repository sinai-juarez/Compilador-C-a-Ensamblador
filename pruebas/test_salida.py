"""
printf / putchar: los valores impresos deben quedar en el arreglo __salida
(inicio de la memoria de datos) y __n_salida debe contar cuántos son.
Se revisa en las 3 arquitecturas con el simulador de pruebas.
"""
import unittest

from compilador import compilar
from compilador.errores import ErrorCompilacion
from pruebas.simulador import SIMULADORES

CODIGO = r'''
#include <stdio.h>
#define N 6
int main() {
    int n = N;
    while (n != 1) {
        n = (n % 2 == 0) ? n / 2 : 3 * n + 1;
        printf("%d ", n);
    }
    putchar('!');
    printf("fin %d %d\n", 7, -3);
    return 0;
}
'''
ESPERADO = [3, 10, 5, 16, 8, 4, 2, 1, ord("!"), 7, -3]


class TestSalida(unittest.TestCase):
    def test_valores_en_memoria(self):
        for destino, Sim in SIMULADORES.items():
            with self.subTest(destino=destino):
                r = compilar(CODIGO, destino)
                self.assertTrue(r["ok"], r["error"])
                sim = Sim(r["ensamblador"])
                sim.ejecutar()
                base = sim.etiquetas["__salida"]
                n = sim.leer(sim.etiquetas["__n_salida"], 4)
                self.assertEqual(n, len(ESPERADO))
                self.assertEqual([sim.leer(base + 4 * k, 4) for k in range(n)], ESPERADO)

    def test_sin_printf_no_hay_salida(self):
        r = compilar("int main() { return 3; }", "riscv")
        self.assertNotIn("__salida", r["ensamblador"])

    def test_printf_sin_cadena(self):
        r = compilar("int main() { int x = 1; printf(x); return 0; }", "riscv")
        self.assertFalse(r["ok"])
        self.assertEqual(r["error"]["fase"], "Semántico")

    def test_errores_switch(self):
        casos = {
            "int main() { case 1: return 0; }": "fuera de un switch",
            "int main() { switch (1) { case 1: case 1: break; } return 0; }": "ya aparece",
            "int main() { switch (1) { default: default: break; } return 0; }": "default",
            "int main() { int x = 2; switch (1) { case x: break; } return 0; }": "constante",
            "int main() { switch (1) { case 1: continue; } return 0; }": "continue",
        }
        for codigo, texto in casos.items():
            with self.subTest(codigo=codigo):
                r = compilar(codigo, "riscv")
                self.assertFalse(r["ok"])
                self.assertIn(texto, r["error"]["mensaje"])

    def test_macro_mal_usada(self):
        r = compilar("#define SUMA(a, b) a + b\nint main() { return SUMA(1); }", "riscv")
        self.assertFalse(r["ok"])
        self.assertEqual(r["error"]["fase"], "Léxico")


if __name__ == "__main__":
    unittest.main()
