# fib.S — Bare-metal RV64I Fibonacci(20) verification program
.section .text.init
.globl _start
_start:
    li   x1, 0
    li   x2, 1
    li   x3, 20
loop:
    add  x4, x1, x2
    mv   x1, x2
    mv   x2, x4
    addi x3, x3, -1
    bne  x3, x0, loop
halt:
    j    halt
