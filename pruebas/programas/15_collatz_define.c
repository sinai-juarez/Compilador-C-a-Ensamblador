// 3n+1 escrito "como en clase": #include, #define, printf, unsigned, const
#include <stdio.h>
#define INICIO 27
#define ES_PAR(x) ((x) % 2 == 0)
#define MAX(a, b) ((a) > (b) ? (a) : (b))

const int LIMITE = 1000;

unsigned int collatz(unsigned int n, int *maximo) {
    unsigned int pasos = 0;
    *maximo = n;
    while (n != 1 && pasos < LIMITE) {
        if (ES_PAR(n))
            n = n / 2;
        else
            n = 3 * n + 1;
        *maximo = MAX(*maximo, n);
        printf("%d\n", n);
        pasos++;
    }
    return pasos;
}

int main(void) {
    int maximo;
    long total = collatz(INICIO, &maximo);
    printf("pasos=%d maximo=%d\n", total, maximo);
    putchar('\n');
    return (total + maximo) % 256;
}
