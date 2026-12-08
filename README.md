# Compilador C → RISC-V / ARM / MIPS

Compilador de un subconjunto de C escrito en Python 3 (sin dependencias externas).

## Fases

| # | Fase | Archivo | Entrada → Salida |
|---|------|---------|------------------|
| 1 | Léxico | `compilador/lexer.py` | texto → tokens |
| 2 | Sintáctico | `compilador/parser.py`, `arbol.py` | tokens → AST |
| 3 | Semántico | `compilador/semantico.py`, `tipos.py` | AST → AST anotado + tabla de símbolos |
| 4 | Intermedio | `compilador/intermedio.py` | AST → TAC (código de tres direcciones) |
| 5 | Backends | `compilador/backends/{riscv,arm,mips}.py` | TAC → ensamblador |
| 6 | Ensamblador + VHDL | `compilador/ensambladores/`, `compilador/backends/vhdl.py`, `compilador/vhdl/riscv/` | ensamblador → código máquina → **procesador segmentado RISC-V** en VHDL con el programa en su ROM |

## Subconjunto de C soportado

- Tipos: `int` (32 bits), `char` (8 bits con signo), `void`, punteros, arreglos de una o varias dimensiones
- Variables globales y locales (con inicializadores `{...}` y `"cadenas"`), ámbitos anidados
- Funciones con parámetros, recursión, prototipos
- `if/else`, `while`, `do-while`, `for`, `break`, `continue`, `return`
- Operadores: `+ - * / % & | ^ ~ << >>`, `== != < <= > >=`, `&& || !` (con cortocircuito),
  `= += -= *= /= %= &= |= ^= <<= >>=`, `++ --` (prefijo y sufijo), `?:`, `,`, `&x`, `*p`, `a[i]`,
  `sizeof`, conversiones `(int)`, `(char)`
- `switch` / `case` / `default` (con caída entre casos y `break`)
- Preprocesador: `#define N 10` y macros con parámetros `#define MAX(a,b) ...`; `#include` se acepta
- Calificadores `const`, `unsigned`, `signed`, `long`, `short`, `static`, `volatile`: se aceptan,
  pero todos los enteros son de 32 bits con signo (hay un aviso para `unsigned`, `long` y `short`)
- `printf`, `putchar`, `puts`: el procesador no tiene pantalla, así que cada valor numérico que se
  imprime se guarda en el arreglo global `__salida` (256 palabras, al inicio de la RAM de datos,
  0x10010000) y `__n_salida` cuenta cuántos hay. El texto del formato no se guarda.
  Ejemplo: `printf("%d\n", n)` dentro del 3n+1 deja la secuencia 82, 41, 124... en la memoria.
- No soportado: `struct`, `union`, `enum`, `float/double`, `goto`, `#ifdef`, `malloc`, `scanf`.
- Parámetros por función: hasta 8 en RISC-V y hasta 4 en ARM y MIPS.

## Uso

```bash
python3 main.py ejemplos/prueba1.c                  # RISC-V en pantalla
python3 main.py ejemplos/prueba1.c --destino arm    # ARM
python3 main.py ejemplos/prueba1.c --destino mips   # MIPS
python3 main.py ejemplos/prueba1.c --hasta tac      # ver una fase: lexer, parser, semantico, tac
python3 main.py ejemplos/prueba1.c --todos          # genera las 3 en salida/
python3 main.py ejemplos/prueba1.c --vhdl          # .s + código máquina + .vhd (procesador RISC-V) en salida/
```

Desde Python (para la página web):

```python
from compilador import compilar
r = compilar(codigo, "mips")   # r["tokens"], r["arbol"], r["tac"], r["ensamblador"], r["error"]
```

## Página web

La página (editor, fases del compilador, ensamblador, emulador y VHDL en el navegador) está en
`Pagina_Web/`. La versión final es la **4.2**:

```bash
cd Pagina_Web/versiones/v4.2
./abrir.sh                     # abre http://localhost:8002/
```

O desde `Pagina_Web/`: `python3 -m http.server 8000` y abrir http://localhost:8000/versiones/v4.2/.
Más detalles en [Pagina_Web/README.md](Pagina_Web/README.md).

## Ejecutar el ensamblador generado

- **RISC-V**: RARS. Al terminar, `main` devuelve su resultado en `a0` y el programa sale con `ecall` 93.
- **MIPS**: MARS. Sale con `syscall` 17 (exit2) usando el resultado de `main` como código.
- **ARM**: ARMv7-A, sintaxis GNU (`arm-linux-gnueabi-as` / QEMU / Raspberry Pi). Sale con `svc #0`, `r7 = 1`.
  `/` y `%` usan una rutina por software (`__division`), así que funciona aunque el núcleo no tenga `sdiv`.

## Pruebas

```bash
python3 -m unittest discover -s pruebas -t . -v
```

- `test_lexer.py`: tokens.
- `test_errores.py`: programas incorrectos rechazados en la fase correcta.
- `test_programas.py`: cada programa de `pruebas/programas/` se compila con **gcc** como referencia,
  y se ejecuta (a) el TAC en `interprete_tac.py` y (b) el ensamblador de las 3 arquitecturas en
  `simulador.py`. Todos los resultados deben coincidir con gcc.

## Procesador VHDL: RISC-V segmentado

El VHDL se genera **solo para el procesador segmentado RISC-V** (el del diagrama de Patterson y
Hennessy). Aunque se elija MIPS o ARM como destino, el `.vhd` es siempre `procesador_riscv` y su ROM
lleva el programa compilado a RISC-V. Las plantillas de `compilador/vhdl/mips/` y `compilador/vhdl/arm/`
ya no se usan.


RISC-V (RV32IM) y MIPS32 segmentados en 5 etapas (IF, ID, EX, MEM, WB) con unidad de adelantamiento,
unidad de detección de riesgos (load-use) y saltos resueltos en ID con IF.Flush.
MIPS no usa ranuras de retardo (igual que MARS por defecto) e incluye HI/LO para mult/div.
ARM (ARMv7, modo ARM) añade barrel shifter, banderas NZCV, ejecución condicional en EX y
adelantamiento de banderas a ID para los saltos condicionales. Su ensamblador convierte
`ldr rX, =valor` en `movw`/`movt` (no hay literal pool: memorias de instrucciones y datos separadas)
y rechaza `push`/`pop` (el backend ARM usa `sub`/`str`/`ldr`/`bx lr` en su lugar).
El archivo `.vhd` generado trae todo: paquetes, procesador, programa (ROM) y testbench.

```bash
ghdl -a --std=08 salida/prueba1_riscv.vhd
ghdl -e --std=08 tb_procesador_riscv
ghdl -r --std=08 tb_procesador_riscv --wave=ondas.ghw   # muestra a0, ciclos y CPI
```

Mapa de memoria: código en 0x00000000 (RISC-V, ARM) o 0x00400000 (MIPS), datos en 0x10010000
(RAM de 64 KB), pila desde 0x10020000 hacia abajo. El programa termina con `ecall`/`syscall`/`svc`
y el resultado queda en a0 / $a0 / r0. Testbench: `tb_procesador_riscv`, `tb_procesador_mips`, `tb_procesador_arm`.
