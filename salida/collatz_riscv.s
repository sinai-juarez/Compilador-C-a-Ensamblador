    # Generado por el compilador C -> RISC-V (RV32IM)
    # Se puede ejecutar en RARS: el resultado de main queda en a0 y es el código de salida

    .data
    .align 2
__salida:
    .space 1024
    .align 2
__n_salida:
    .space 4

    .text
    .globl _start
_start:
    call main
    li a7, 93            # exit(a0)
    ecall

    # ---------- función pasos_collatz ----------
    .globl pasos_collatz
pasos_collatz:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -56
    # parámetro n <- a0
    sw a0, -12(s0)
    # pasos = 0
    li t0, 0
    sw t0, -16(s0)
_L1:
    # t1 = n != 1
    lw t1, -12(s0)
    li t2, 1
    sub t0, t1, t2
    snez t0, t0
    sw t0, -20(s0)
    # ifFalse t1 goto L2
    lw t0, -20(s0)
    beqz t0, _L2
    # t2 = n % 2
    lw t1, -12(s0)
    li t2, 2
    rem t0, t1, t2
    sw t0, -24(s0)
    # t3 = t2 == 0
    lw t1, -24(s0)
    li t2, 0
    sub t0, t1, t2
    seqz t0, t0
    sw t0, -28(s0)
    # ifFalse t3 goto L3
    lw t0, -28(s0)
    beqz t0, _L3
    # t4 = n / 2
    lw t1, -12(s0)
    li t2, 2
    div t0, t1, t2
    sw t0, -32(s0)
    # n = t4
    lw t0, -32(s0)
    sw t0, -12(s0)
    # goto L4
    j _L4
_L3:
    # t5 = 3 * n
    li t1, 3
    lw t2, -12(s0)
    mul t0, t1, t2
    sw t0, -36(s0)
    # t6 = t5 + 1
    lw t1, -36(s0)
    addi t0, t1, 1
    sw t0, -40(s0)
    # n = t6
    lw t0, -40(s0)
    sw t0, -12(s0)
_L4:
    # t7 = pasos + 1
    lw t1, -16(s0)
    addi t0, t1, 1
    sw t0, -44(s0)
    # pasos = t7
    lw t0, -44(s0)
    sw t0, -16(s0)
    # goto L1
    j _L1
_L2:
    # return pasos
    lw a0, -16(s0)
_fin_pasos_collatz:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret

    # ---------- función main ----------
    .globl main
main:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -56
    # n = 27
    li t0, 27
    sw t0, -12(s0)
    # t1 = call pasos_collatz(n)
    lw a0, -12(s0)
    call pasos_collatz
    sw a0, -20(s0)
    # p = t1
    lw t0, -20(s0)
    sw t0, -16(s0)
    # t2 = &__salida
    la t0, __salida
    sw t0, -24(s0)
    # t3 = __n_salida
    la t6, __n_salida
    lw t0, 0(t6)
    sw t0, -28(s0)
    # t4 = __n_salida + 1
    la t6, __n_salida
    lw t1, 0(t6)
    addi t0, t1, 1
    sw t0, -32(s0)
    # __n_salida = t4
    lw t0, -32(s0)
    la t6, __n_salida
    sw t0, 0(t6)
    # t5 = t3 & 255
    lw t1, -28(s0)
    andi t0, t1, 255
    sw t0, -36(s0)
    # t6 = t5 * 4
    lw t1, -36(s0)
    li t2, 4
    mul t0, t1, t2
    sw t0, -40(s0)
    # t7 = t2 + t6
    lw t1, -24(s0)
    lw t2, -40(s0)
    add t0, t1, t2
    sw t0, -44(s0)
    # *t7 = p
    lw t1, -44(s0)
    lw t2, -16(s0)
    sw t2, 0(t1)
    # return p
    lw a0, -16(s0)
_fin_main:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret
