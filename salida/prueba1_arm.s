    @ Generado por el compilador C -> ARM (ARMv7-A)
    @ Al terminar main se llama a exit(r0) de Linux (svc #0, r7 = 1)
    .syntax unified
    .arch armv7-a
    .arm

    .text
    .global _start
_start:
    bl main
    mov r7, #1            @ exit(r0)
    svc #0
_fin_programa:
    b _fin_programa

    @ ---------- función suma ----------
    .globl suma
suma:
    sub sp, sp, #8
    str lr, [sp, #4]
    str fp, [sp]
    mov fp, sp
    sub sp, sp, #16
    @ parámetro a <- r0
    str r0, [fp, #-4]
    @ parámetro b <- r1
    str r1, [fp, #-8]
    @ t1 = a + b
    ldr r1, [fp, #-4]
    ldr r2, [fp, #-8]
    add r0, r1, r2
    str r0, [fp, #-12]
    @ return t1
    ldr r0, [fp, #-12]
_fin_suma:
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
    sub sp, sp, #24
    @ x = 5
    mov r0, #5
    str r0, [fp, #-4]
    @ y = 10
    mov r0, #10
    str r0, [fp, #-8]
    @ t1 = x <= y
    ldr r1, [fp, #-4]
    ldr r2, [fp, #-8]
    cmp r1, r2
    mov r0, #0
    movle r0, #1
    str r0, [fp, #-12]
    @ ifFalse t1 goto L2
    ldr r0, [fp, #-12]
    cmp r0, #0
    beq _L2
    @ t2 = x
    ldr r0, [fp, #-4]
    str r0, [fp, #-16]
    @ t3 = y
    ldr r0, [fp, #-8]
    str r0, [fp, #-20]
    @ t4 = call suma(t2, t3)
    ldr r0, [fp, #-16]
    ldr r1, [fp, #-20]
    bl suma
    str r0, [fp, #-24]
    @ x = t4
    ldr r0, [fp, #-24]
    str r0, [fp, #-4]
_L2:
    @ return x
    ldr r0, [fp, #-4]
_fin_main:
    mov sp, fp
    ldr lr, [sp, #4]
    ldr fp, [sp]
    add sp, sp, #8
    bx lr
    .ltorg                 @ constantes de 'ldr rX, =valor'
