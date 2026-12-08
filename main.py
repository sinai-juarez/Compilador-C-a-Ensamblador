"""
Programa principal: conecta las fases en orden.

Uso:
    python3 main.py ejemplos/prueba1.c                    # RISC-V en pantalla
    python3 main.py ejemplos/prueba1.c --destino mips     # MIPS en pantalla
    python3 main.py ejemplos/prueba1.c --hasta tac        # ver solo una fase
    python3 main.py ejemplos/prueba1.c --todos            # guarda .s/.asm de las 3 en salida/
    python3 main.py ejemplos/prueba1.c --destino arm -o salida/prog_arm.s
    python3 main.py ejemplos/prueba1.c --vhdl             # RISC-V -> procesador segmentado VHDL

Fases para --hasta: lexer, parser, semantico, tac, codigo
"""
import argparse
import os
import sys

from compilador import DESTINOS, EXTENSION, generador
from compilador.arbol import imprimir_arbol
from compilador.errores import ErrorCompilacion
from compilador.intermedio import generar_tac
from compilador.lexer import tokenize
from compilador.parser import parse
from compilador.semantico import analizar

FASES = ["lexer", "parser", "semantico", "tac", "codigo"]
DIR_PROYECTO = os.path.dirname(os.path.abspath(__file__))
EJEMPLO = os.path.join(DIR_PROYECTO, "ejemplos", "prueba1.c")
DIR_SALIDA = os.path.join(DIR_PROYECTO, "salida")


def main():
    ap = argparse.ArgumentParser(description="Compilador C -> RISC-V / ARM / MIPS")
    ap.add_argument("archivo", nargs="?", default=EJEMPLO,
                    help="programa en C (por defecto ejemplos/prueba1.c)")
    ap.add_argument("--destino", choices=DESTINOS, default="riscv")
    ap.add_argument("--hasta", choices=FASES, default="codigo",
                    help="detenerse en esta fase y mostrar su resultado")
    ap.add_argument("-o", "--salida", help="archivo donde guardar el ensamblador")
    ap.add_argument("--todos", action="store_true",
                    help="generar las tres arquitecturas en la carpeta salida/")
    ap.add_argument("--vhdl", action="store_true",
                    help="generar el VHDL del procesador segmentado RISC-V con el programa en su ROM (salida/)")
    args = ap.parse_args()
    if args.archivo == EJEMPLO:
        print(f"(sin archivo: se compila {os.path.relpath(EJEMPLO, DIR_PROYECTO)})", file=sys.stderr)

    with open(args.archivo, encoding="utf-8") as f:
        codigo = f.read()

    try:
        # Fase 1: léxico
        avisos = []
        tokens = tokenize(codigo, avisos)
        if args.hasta == "lexer":
            for t in tokens:
                print(t)
            return

        # Fase 2: sintáctico
        ast = parse(tokens)
        if args.hasta == "parser":
            print(imprimir_arbol(ast))
            return

        # Fase 3: semántico
        prog = analizar(ast)
        for linea, msg in avisos + prog.avisos:
            print(f"aviso (línea {linea}): {msg}", file=sys.stderr)
        if args.hasta == "semantico":
            print(imprimir_arbol(ast))
            print("Análisis semántico correcto")
            return

        # Fase 4: código intermedio
        tac = generar_tac(prog)
        if args.hasta == "tac":
            print(tac)
            return

        # Fase 5: ensamblador
        if args.todos:
            base = os.path.splitext(os.path.basename(args.archivo))[0]
            os.makedirs(DIR_SALIDA, exist_ok=True)
            for d in DESTINOS:
                ruta = os.path.join(DIR_SALIDA, f"{base}_{d}{EXTENSION[d]}")
                with open(ruta, "w", encoding="utf-8") as f:
                    f.write(generador(d)(tac))
                print(f"generado {os.path.relpath(ruta, DIR_PROYECTO)}")
            return

        asm = generador(args.destino)(tac)

        # Fase 6: ensamblador -> código máquina -> VHDL del procesador segmentado RISC-V
        if args.vhdl:
            from compilador.backends import vhdl
            base = os.path.splitext(os.path.basename(args.archivo))[0]
            os.makedirs(DIR_SALIDA, exist_ok=True)
            asm_riscv = asm if args.destino == "riscv" else generador("riscv")(tac)
            if args.destino != "riscv":
                print("aviso: el VHDL es del procesador segmentado RISC-V; "
                      "la ROM lleva el programa compilado a RISC-V", file=sys.stderr)
            rutas = {
                f"{base}_{args.destino}{EXTENSION[args.destino]}": asm,
                f"{base}_{args.destino}_maquina.txt": vhdl.listado(asm, args.destino),
                f"{base}_riscv.vhd": vhdl.generar(asm_riscv, "riscv"),
            }
            for nombre, contenido in rutas.items():
                ruta = os.path.join(DIR_SALIDA, nombre)
                with open(ruta, "w", encoding="utf-8") as f:
                    f.write(contenido + ("" if contenido.endswith("\n") else "\n"))
                print(f"generado {os.path.relpath(ruta, DIR_PROYECTO)}")
            return

        if args.salida:
            with open(args.salida, "w", encoding="utf-8") as f:
                f.write(asm)
            print(f"generado {args.salida}")
        else:
            print(asm, end="")

    except ErrorCompilacion as e:
        print(e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
