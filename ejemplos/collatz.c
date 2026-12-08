#include <stdio.h>
#define LIMITE 10

int pasos_collatz(int n) {
    int pasos = 0;
    while (n != 1) {
        if (n % 2 == 0)
            n = n / 2;
        else
            n = 3 * n + 1;
        pasos++;
    }
    return pasos;
}

int main() {
    int n = 27;
    int p = pasos_collatz(n);
    printf("%d\n", p);
    return p;
}
