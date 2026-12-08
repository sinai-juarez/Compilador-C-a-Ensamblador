    @ Generado por el compilador C -> ARM (ARMv7-A)
    @ Al terminar main se llama a exit(r0) de Linux (svc #0, r7 = 1)
    .syntax unified
    .arch armv7-a
    .arm

    .data
    .align 2
__salida:
    .space 1024
    .align 2
__n_salida:
    .space 4

    .text
    .global _start
_start:
    bl main
    mov r7, #1            @ exit(r0)
    svc #0
_fin_programa:
    b _fin_programa

    @ ---------- función pasos_collatz ----------
    .globl pasos_collatz
pasos_collatz:
    sub sp, sp, #8
    str lr, [sp, #4]
    str fp, [sp]
    mov fp, sp
    sub sp, sp, #40
    @ parámetro n <- r0
    str r0, [fp, #-4]
    @ pasos = 0
    mov r0, #0
    str r0, [fp, #-8]
_L1:
    @ t1 = n != 1
    ldr r1, [fp, #-4]
    cmp r1, #1
    mov r0, #0
    movne r0, #1
    str r0, [fp, #-12]
    @ ifFalse t1 goto L2
    ldr r0, [fp, #-12]
    cmp r0, #0
    beq _L2
    @ t2 = n % 2
    ldr r1, [fp, #-4]
    mov r2, #2
    mov r0, r1
    mov r1, r2
    bl __division
    mov r0, r1
    str r0, [fp, #-16]
    @ t3 = t2 == 0
    ldr r1, [fp, #-16]
    cmp r1, #0
    mov r0, #0
    moveq r0, #1
    str r0, [fp, #-20]
    @ ifFalse t3 goto L3
    ldr r0, [fp, #-20]
    cmp r0, #0
    beq _L3
    @ t4 = n / 2
    ldr r1, [fp, #-4]
    mov r2, #2
    mov r0, r1
    mov r1, r2
    bl __division
    str r0, [fp, #-24]
    @ n = t4
    ldr r0, [fp, #-24]
    str r0, [fp, #-4]
    @ goto L4
    b _L4
_L3:
    @ t5 = 3 * n
    mov r1, #3
    ldr r2, [fp, #-4]
    mul r0, r1, r2
    str r0, [fp, #-28]
    @ t6 = t5 + 1
    ldr r1, [fp, #-28]
    add r0, r1, #1
    str r0, [fp, #-32]
    @ n = t6
    ldr r0, [fp, #-32]
    str r0, [fp, #-4]
_L4:
    @ t7 = pasos + 1
    ldr r1, [fp, #-8]
    add r0, r1, #1
    str r0, [fp, #-36]
    @ pasos = t7
    ldr r0, [fp, #-36]
    str r0, [fp, #-8]
    @ goto L1
    b _L1
_L2:
    @ return pasos
    ldr r0, [fp, #-8]
_fin_pasos_collatz:
    mov sp, fp
    ldr lr, [sp, #4]
    ldr fp, [sp]
    add sp, sp, #8
    bx lr
    .ltorg                 @ constantes de 'ldr rX, =valor'

    @ ---------- función main ----------
    .globl main
main:
    sub sp, sp, #8
    str lr, [sp, #4]
    str fp, [sp]
    mov fp, sp
    sub sp, sp, #40
    @ n = 27
    mov r0, #27
    str r0, [fp, #-4]
    @ t1 = call pasos_collatz(n)
    ldr r0, [fp, #-4]
    bl pasos_collatz
    str r0, [fp, #-12]
    @ p = t1
    ldr r0, [fp, #-12]
    str r0, [fp, #-8]
    @ t2 = &__salida
    ldr r0, =__salida
    str r0, [fp, #-16]
    @ t3 = __n_salida
    ldr ip, =__n_salida
    ldr r0, [ip]
    str r0, [fp, #-20]
    @ t4 = __n_salida + 1
    ldr ip, =__n_salida
    ldr r1, [ip]
    add r0, r1, #1
    str r0, [fp, #-24]
    @ __n_salida = t4
    ldr r0, [fp, #-24]
    ldr ip, =__n_salida
    str r0, [ip]
    @ t5 = t3 & 255
    ldr r1, [fp, #-20]
    and r0, r1, #255
    str r0, [fp, #-28]
    @ t6 = t5 * 4
    ldr r1, [fp, #-28]
    mov r2, #4
    mul r0, r1, r2
    str r0, [fp, #-32]
    @ t7 = t2 + t6
    ldr r1, [fp, #-16]
    ldr r2, [fp, #-32]
    add r0, r1, r2
    str r0, [fp, #-36]
    @ *t7 = p
    ldr r1, [fp, #-36]
    ldr r2, [fp, #-8]
    str r2, [r1]
    @ return p
    ldr r0, [fp, #-8]
_fin_main:
    mov sp, fp
    ldr lr, [sp, #4]
    ldr fp, [sp]
    add sp, sp, #8
    bx lr
    .ltorg                 @ constantes de 'ldr rX, =valor'

    @ ---------- rutina auxiliar: división entera con signo ----------
    @ Entrada: r0 = dividendo, r1 = divisor
    @ Salida:  r0 = cociente (trunca hacia cero), r1 = residuo (signo del dividendo)
__division:
    sub sp, sp, #8
    str r4, [sp, #4]        @ se preservan r4 y r5
    str r5, [sp]
    eor r4, r0, r1          @ bit 31 de r4 = signo del cociente
    mov r5, r0              @ signo del residuo = signo del dividendo
    cmp r0, #0
    rsblt r0, r0, #0        @ r0 = |r0|
    cmp r1, #0
    rsblt r1, r1, #0        @ r1 = |r1|
    mov r2, #0              @ cociente
    mov r3, #0              @ residuo parcial
    mov ip, #32             @ 32 iteraciones (división por restas sucesivas)
__division_ciclo:
    lsls r0, r0, #1         @ siguiente bit del dividendo -> acarreo
    adc r3, r3, r3          @ residuo = residuo*2 + bit
    lsl r2, r2, #1
    cmp r3, r1
    subhs r3, r3, r1        @ si residuo >= divisor: restar
    orrhs r2, r2, #1        @ y poner un 1 en el cociente
    subs ip, ip, #1
    bne __division_ciclo
    cmp r4, #0
    rsblt r2, r2, #0        @ aplicar signo al cociente
    cmp r5, #0
    rsblt r3, r3, #0        @ aplicar signo al residuo
    mov r0, r2
    mov r1, r3
    ldr r4, [sp, #4]
    ldr r5, [sp]
    add sp, sp, #8
    bx lr
