int contador = 100;
int x = 1;

void incrementar(int veces) {
    while (veces-- > 0) contador++;
}

int main() {
    int x = 10;          // oculta a la global
    {
        int x = 20;
        contador += x;   // 120
    }
    incrementar(x);      // 130
    contador -= ++x;     // x = 11 -> 119
    contador <<= 1;      // 238
    contador |= 1;       // 239
    return contador - x; // 228
}
