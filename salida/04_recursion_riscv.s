    # Generado por el compilador C -> RISC-V (RV32IM)
    # Se puede ejecutar en RARS: el resultado de main queda en a0 y es el código de salida

    .text
    .globl _start
_start:
    call main
    li a7, 93            # exit(a0)
    ecall

    # ---------- función factorial ----------
    .globl factorial
factorial:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -40
    # parámetro n <- a0
    sw a0, -12(s0)
    # t1 = n <= 1
    lw t1, -12(s0)
    li t2, 1
    slt t0, t2, t1
    xori t0, t0, 1
    sw t0, -16(s0)
    # ifFalse t1 goto L2
    lw t0, -16(s0)
    beqz t0, _L2
    # return 1
    li a0, 1
    j _fin_factorial
_L2:
    # t2 = n - 1
    lw t1, -12(s0)
    addi t0, t1, -1
    sw t0, -20(s0)
    # t3 = call factorial(t2)
    lw a0, -20(s0)
    call factorial
    sw a0, -24(s0)
    # t4 = n * t3
    lw t1, -12(s0)
    lw t2, -24(s0)
    mul t0, t1, t2
    sw t0, -28(s0)
    # return t4
    lw a0, -28(s0)
_fin_factorial:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret

    # ---------- función fib ----------
    .globl fib
fib:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -40
    # parámetro n <- a0
    sw a0, -12(s0)
    # t2 = n < 2
    lw t1, -12(s0)
    slti t0, t1, 2
    sw t0, -20(s0)
    # ifFalse t2 goto L3
    lw t0, -20(s0)
    beqz t0, _L3
    # t1 = n
    lw t0, -12(s0)
    sw t0, -16(s0)
    # goto L4
    j _L4
_L3:
    # t3 = n - 1
    lw t1, -12(s0)
    addi t0, t1, -1
    sw t0, -24(s0)
    # t4 = call fib(t3)
    lw a0, -24(s0)
    call fib
    sw a0, -28(s0)
    # t5 = n - 2
    lw t1, -12(s0)
    addi t0, t1, -2
    sw t0, -32(s0)
    # t6 = call fib(t5)
    lw a0, -32(s0)
    call fib
    sw a0, -36(s0)
    # t7 = t4 + t6
    lw t1, -28(s0)
    lw t2, -36(s0)
    add t0, t1, t2
    sw t0, -40(s0)
    # t1 = t7
    lw t0, -40(s0)
    sw t0, -16(s0)
_L4:
    # return t1
    lw a0, -16(s0)
_fin_fib:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret

    # ---------- función mcd ----------
    .globl mcd
mcd:
    addi sp, sp, -8
    sw ra, 4(sp)
    sw s0, 0(sp)
    addi s0, sp, 8
    addi sp, sp, -40
    # parámetro a <- a0
    sw a0, -12(s0)
    # parámetro b <- a1
    sw a1, -16(s0)
_L5:
    # t1 = b != 0
    lw t1, -16(s0)
    li t2, 0
    sub t0, t1, t2
    snez t0, t0
    sw t0, -24(s0)
    # ifFalse t1 goto L6
    lw t0, -24(s0)
    beqz t0, _L6
    # t = b
    lw t0, -16(s0)
    sw t0, -20(s0)
    # t2 = a % b
    lw t1, -12(s0)
    lw t2, -16(s0)
    rem t0, t1, t2
    sw t0, -28(s0)
    # b = t2
    lw t0, -28(s0)
    sw t0, -16(s0)
    # a = t
    lw t0, -20(s0)
    sw t0, -12(s0)
    # goto L5
    j _L5
_L6:
    # return a
    lw a0, -12(s0)
_fin_mcd:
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
    # t1 = call factorial(5)
    li a0, 5
    call factorial
    sw a0, -12(s0)
    # t2 = call fib(10)
    li a0, 10
    call fib
    sw a0, -16(s0)
    # t3 = t1 + t2
    lw t1, -12(s0)
    lw t2, -16(s0)
    add t0, t1, t2
    sw t0, -20(s0)
    # t4 = call mcd(48, 36)
    li a0, 48
    li a1, 36
    call mcd
    sw a0, -24(s0)
    # t5 = t3 + t4
    lw t1, -20(s0)
    lw t2, -24(s0)
    add t0, t1, t2
    sw t0, -28(s0)
    # return t5
    lw a0, -28(s0)
_fin_main:
    addi sp, s0, -8
    lw ra, 4(sp)
    lw s0, 0(sp)
    addi sp, sp, 8
    ret
