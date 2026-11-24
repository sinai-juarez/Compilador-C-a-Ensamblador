# Compilador C → RISC-V / ARM / MIPS

Compilador de un subconjunto de C a ensamblador **RISC-V**, **ARM** y **MIPS** que corre
directamente en el navegador. Además de traducir tu programa, muestra cada fase del compilador y
genera un **procesador segmentado de 5 etapas en VHDL** con tu programa ya cargado en la ROM, listo
para simularlo en GHDL.

**Pruébalo aquí:** https://sinai-juarez.github.io/Compilador-C-a-Ensamblador/

No hay nada que instalar: abre la liga, escribe C y presiona **Compilar** (o `Ctrl+Enter`).

---

## Qué puedes hacer

- **Escribir C** en un editor con resaltado y números de línea. Si hay un error, se marca la línea
  exacta y la fase del compilador que lo detectó.
- **Elegir la arquitectura** (RISC-V, ARM o MIPS) y ver el ensamblador al lado de tu código.
- **Recorrer las fases** del compilador en la vista *Resultados*:

  | Fase | Qué ves |
  |---|---|
  | Léxico | Tabla de tokens |
  | Sintáctico | Árbol sintáctico como grafo (se puede mover, acercar y plegar) |
  | Semántico | El mismo árbol con el tipo de cada expresión |
  | TAC | Código de tres direcciones |
  | Generación | Ensamblador |
  | Ensamblador | Código máquina (dirección, palabra de 32 bits e instrucción) |
  | VHDL | Vista previa del archivo `.vhd` antes de descargarlo |

- **Descargar** el ensamblador (`.s` / `.asm`), el VHDL (`.vhd`) y tu código (`.c`).
- **Guardar tus programas** en *Mis programas* (se quedan en tu navegador) o abrir uno de los
  18 ejemplos incluidos.

## Qué acepta el compilador

- Tipos `int`, `char`, `void`, punteros y arreglos de una o varias dimensiones.
- Funciones con parámetros, recursión y prototipos.
- `if/else`, `while`, `do-while`, `for`, `switch`, `break`, `continue`, `return`.
- Operadores aritméticos, lógicos (con cortocircuito), de bits, asignación compuesta, `++`/`--`,
  `?:`, `&x`, `*p`, `a[i]`, `sizeof` y conversiones.
- `#define` con y sin parámetros.
- `printf`, `putchar` y `puts`: como el procesador no tiene pantalla, los valores impresos se
  guardan en el arreglo `__salida` al inicio de la memoria de datos (`0x10010000`).

No soporta `struct`, `union`, `enum`, `float`/`double`, `goto`, `malloc` ni `scanf`.

## El procesador en VHDL

El archivo `.vhd` trae todo en uno: paquetes, procesador, programa en la ROM y testbench.

- **RISC-V (RV32IM) y MIPS32:** 5 etapas (IF, ID, EX, MEM, WB), adelantamiento, detección de
  riesgos load-use y saltos resueltos en ID.
- **ARM (ARMv7):** además, barrel shifter, banderas NZCV y ejecución condicional.

Para simularlo:

```bash
ghdl -a --std=08 programa_riscv.vhd
ghdl -e --std=08 tb_procesador_riscv
ghdl -r --std=08 tb_procesador_riscv --wave=ondas.ghw
```

Cambia `riscv` por `arm` o `mips` según el archivo que descargaste. Al terminar, el resultado de
`main` queda en `a0` / `$a0` / `r0`.

## Cómo funciona por dentro

El compilador está escrito en **Python** (solo biblioteca estándar) y pasa por estas fases:

```
C → Léxico → Sintáctico → Semántico → TAC → Ensamblador → Código máquina → VHDL
```

La página no usa servidor: el compilador corre en tu navegador gracias a
[Pyodide](https://pyodide.org) (Python compilado a WebAssembly), dentro de un *Web Worker* para que
la página no se congele mientras compila. La primera carga descarga Pyodide (unos 10 MB); después
queda en la caché del navegador.

```
index.html             página
css/estilos.css        estilos
js/app.js              interfaz: compilar, paneles, consola y descargas
js/editor.js           editor de C (CodeMirror 6)
js/vistas.js           barra lateral: Editor, Resultados, Ejemplos, Mis programas
js/arbol-grafo.js      árbol sintáctico dibujado como grafo
js/resaltado.js        colores del ensamblador y del VHDL
js/menu-programas.js   abrir, guardar y descargar programas
js/worker.js           carga Pyodide fuera del hilo de la página
js/motor.js            instala el compilador dentro de Pyodide
py/puente.py           llama al compilador y devuelve el resultado en JSON
data/compilador.json   copia del compilador (.py y plantillas .vhd)
data/ejemplos.json     programas de ejemplo
herramientas/          empaquetador y pruebas en Python
pruebas_js/            pruebas en JavaScript
```

## Correrlo en tu computadora

```bash
git clone https://github.com/sinai-juarez/Compilador-C-a-Ensamblador.git
cd Compilador-C-a-Ensamblador
python3 -m http.server 8000
```

Abre http://localhost:8000/. Abrir `index.html` con doble clic no funciona, porque el worker y los
módulos necesitan un servidor.

## Actualizar el compilador

La página usa una copia del compilador guardada en `data/`. Si cambias el código del compilador,
regenera la copia y súbela:

```bash
python3 herramientas/empaquetar.py --origen /ruta/al/proyecto
git add data && git commit -m "Actualizar compilador" && git push
```

La carpeta de `--origen` debe contener `compilador/`, `ejemplos/` y `pruebas/programas/`.

## Pruebas

```bash
python3 -m unittest discover -s herramientas -p "test_*.py"   # empaquetador y puente
node --test pruebas_js/                                        # lógica de la página
```
