int criba(int n) {
    char es_compuesto[1000] = {0};
    int primos = 0;
    for (int i = 2; i < n; i++) {
        if (!es_compuesto[i]) {
            primos++;
            for (int j = i * i; j < n; j += i) es_compuesto[j] = 1;
        }
    }
    return primos;
}

int main() {
    int grande[600];
    for (int i = 0; i < 600; i++) grande[i] = i;
    return criba(1000) + grande[599] % 100;   // 168 + 99 = 267 -> 11
}
