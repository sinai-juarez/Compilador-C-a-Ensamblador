    # Generado por el compilador C -> MIPS (MIPS32)
    # Se puede ejecutar en MARS: el resultado de main es el código de salida

    .text
    .globl _start
_start:
    jal main
    move $a0, $v0
    li $v0, 17            # exit2 (MARS): termina con código $a0
    syscall

    # ---------- función suma ----------
    .globl suma
suma:
    addiu $sp, $sp, -8
    sw $ra, 4($sp)
    sw $fp, 0($sp)
    addiu $fp, $sp, 8
    addiu $sp, $sp, -16
    # parámetro a <- $a0
    sw $a0, -12($fp)
    # parámetro b <- $a1
    sw $a1, -16($fp)
    # t1 = a + b
    lw $t1, -12($fp)
    lw $t2, -16($fp)
    addu $t0, $t1, $t2
    sw $t0, -20($fp)
    # return t1
    lw $v0, -20($fp)
_fin_suma:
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
    addiu $sp, $sp, -24
    # x = 5
    li $t0, 5
    sw $t0, -12($fp)
    # y = 10
    li $t0, 10
    sw $t0, -16($fp)
    # t1 = x <= y
    lw $t1, -12($fp)
    lw $t2, -16($fp)
    slt $t0, $t2, $t1
    xori $t0, $t0, 1
    sw $t0, -20($fp)
    # ifFalse t1 goto L2
    lw $t0, -20($fp)
    beq $t0, $zero, _L2
    # t2 = x
    lw $t0, -12($fp)
    sw $t0, -24($fp)
    # t3 = y
    lw $t0, -16($fp)
    sw $t0, -28($fp)
    # t4 = call suma(t2, t3)
    lw $a0, -24($fp)
    lw $a1, -28($fp)
    jal suma
    sw $v0, -32($fp)
    # x = t4
    lw $t0, -32($fp)
    sw $t0, -12($fp)
_L2:
    # return x
    lw $v0, -12($fp)
_fin_main:
    addiu $sp, $fp, -8
    lw $ra, 4($sp)
    lw $fp, 0($sp)
    addiu $sp, $sp, 8
    jr $ra
