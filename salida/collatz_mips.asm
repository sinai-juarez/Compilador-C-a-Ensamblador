    # Generado por el compilador C -> MIPS (MIPS32)
    # Se puede ejecutar en MARS: el resultado de main es el código de salida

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
    jal main
    move $a0, $v0
    li $v0, 17            # exit2 (MARS): termina con código $a0
    syscall

    # ---------- función pasos_collatz ----------
    .globl pasos_collatz
pasos_collatz:
    addiu $sp, $sp, -8
    sw $ra, 4($sp)
    sw $fp, 0($sp)
    addiu $fp, $sp, 8
    addiu $sp, $sp, -40
    # parámetro n <- $a0
    sw $a0, -12($fp)
    # pasos = 0
    li $t0, 0
    sw $t0, -16($fp)
_L1:
    # t1 = n != 1
    lw $t1, -12($fp)
    li $t2, 1
    subu $t0, $t1, $t2
    sltu $t0, $zero, $t0
    sw $t0, -20($fp)
    # ifFalse t1 goto L2
    lw $t0, -20($fp)
    beq $t0, $zero, _L2
    # t2 = n % 2
    lw $t1, -12($fp)
    li $t2, 2
    div $t1, $t2
    mfhi $t0
    sw $t0, -24($fp)
    # t3 = t2 == 0
    lw $t1, -24($fp)
    li $t2, 0
    subu $t0, $t1, $t2
    sltiu $t0, $t0, 1
    sw $t0, -28($fp)
    # ifFalse t3 goto L3
    lw $t0, -28($fp)
    beq $t0, $zero, _L3
    # t4 = n / 2
    lw $t1, -12($fp)
    li $t2, 2
    div $t1, $t2
    mflo $t0
    sw $t0, -32($fp)
    # n = t4
    lw $t0, -32($fp)
    sw $t0, -12($fp)
    # goto L4
    j _L4
_L3:
    # t5 = 3 * n
    li $t1, 3
    lw $t2, -12($fp)
    mul $t0, $t1, $t2
    sw $t0, -36($fp)
    # t6 = t5 + 1
    lw $t1, -36($fp)
    addiu $t0, $t1, 1
    sw $t0, -40($fp)
    # n = t6
    lw $t0, -40($fp)
    sw $t0, -12($fp)
_L4:
    # t7 = pasos + 1
    lw $t1, -16($fp)
    addiu $t0, $t1, 1
    sw $t0, -44($fp)
    # pasos = t7
    lw $t0, -44($fp)
    sw $t0, -16($fp)
    # goto L1
    j _L1
_L2:
    # return pasos
    lw $v0, -16($fp)
_fin_pasos_collatz:
    addiu $sp, $fp, -8
    lw $ra, 4($sp)
    lw $fp, 0($sp)
    addiu $sp, $sp, 8
    jr $ra

    # ---------- función main ----------
    .globl main
main:
    addiu $sp, $sp, -8
    sw $ra, 4($sp)
    sw $fp, 0($sp)
    addiu $fp, $sp, 8
    addiu $sp, $sp, -40
    # n = 27
    li $t0, 27
    sw $t0, -12($fp)
    # t1 = call pasos_collatz(n)
    lw $a0, -12($fp)
    jal pasos_collatz
    sw $v0, -20($fp)
    # p = t1
    lw $t0, -20($fp)
    sw $t0, -16($fp)
    # t2 = &__salida
    la $t0, __salida
    sw $t0, -24($fp)
    # t3 = __n_salida
    la $t9, __n_salida
    lw $t0, 0($t9)
    sw $t0, -28($fp)
    # t4 = __n_salida + 1
    la $t9, __n_salida
    lw $t1, 0($t9)
    addiu $t0, $t1, 1
    sw $t0, -32($fp)
    # __n_salida = t4
    lw $t0, -32($fp)
    la $t9, __n_salida
    sw $t0, 0($t9)
    # t5 = t3 & 255
    lw $t1, -28($fp)
    andi $t0, $t1, 255
    sw $t0, -36($fp)
    # t6 = t5 * 4
    lw $t1, -36($fp)
    li $t2, 4
    mul $t0, $t1, $t2
    sw $t0, -40($fp)
    # t7 = t2 + t6
    lw $t1, -24($fp)
    lw $t2, -40($fp)
    addu $t0, $t1, $t2
    sw $t0, -44($fp)
    # *t7 = p
    lw $t1, -44($fp)
    lw $t2, -16($fp)
    sw $t2, 0($t1)
    # return p
    lw $v0, -16($fp)
_fin_main:
    addiu $sp, $fp, -8
    lw $ra, 4($sp)
    lw $fp, 0($sp)
    addiu $sp, $sp, 8
    jr $ra
