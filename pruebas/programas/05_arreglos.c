int datos[8] = {5, 3, 8, 1, 9, 2, 7, 4};

void ordenar(int v[], int n) {
    for (int i = 0; i < n - 1; i++)
        for (int j = 0; j < n - 1 - i; j++)
            if (v[j] > v[j + 1]) {
                int t = v[j];
                v[j] = v[j + 1];
                v[j + 1] = t;
            }
}

int main() {
    int local[5] = {10, 20};
    int suma = 0;
    ordenar(datos, 8);
    for (int i = 0; i < 8; i++) suma = suma * 3 + datos[i];
    local[4] = 7;
    for (int i = 0; i < 5; i++) suma += local[i];
    return suma % 256;
}
