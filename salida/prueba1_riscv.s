    # Generado por el compilador C -> RISC-V (RV32IM)
    # Se puede ejecutar en RARS: el resultado de main queda en a0 y es el código de salida

    .text
    .globl _start
_start:
    call main
    li a7, 93            # exit(a0)
    ecall

    # ---------- función suma ----------
    .globl suma
suma:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -24
    # parámetro a <- a0
    sw a0, -12(s0)
    # parámetro b <- a1
    sw a1, -16(s0)
    # t1 = a + b
    lw t1, -12(s0)
    lw t2, -16(s0)
    add t0, t1, t2
    sw t0, -20(s0)
    # return t1
    lw a0, -20(s0)
_fin_suma:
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
    addi sp, sp, -40
    # x = 5
    li t0, 5
    sw t0, -12(s0)
    # y = 10
    li t0, 10
    sw t0, -16(s0)
    # t1 = x <= y
    lw t1, -12(s0)
    lw t2, -16(s0)
    slt t0, t2, t1
    xori t0, t0, 1
    sw t0, -20(s0)
    # ifFalse t1 goto L2
    lw t0, -20(s0)
    beqz t0, _L2
    # t2 = x
    lw t0, -12(s0)
    sw t0, -24(s0)
    # t3 = y
    lw t0, -16(s0)
    sw t0, -28(s0)
    # t4 = call suma(t2, t3)
    lw a0, -24(s0)
    lw a1, -28(s0)
    call suma
    sw a0, -32(s0)
    # x = t4
    lw t0, -32(s0)
    sw t0, -12(s0)
_L2:
    # return x
    lw a0, -12(s0)
_fin_main:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret
