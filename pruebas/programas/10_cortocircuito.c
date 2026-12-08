int llamadas = 0;

int marcar(int v) {
    llamadas = llamadas + 1;
    return v;
}

int main() {
    int r = 0;
    if (marcar(0) && marcar(1)) r += 100;   // solo 1 llamada
    if (marcar(1) || marcar(1)) r += 10;    // solo 1 llamada
    r += (marcar(1) && marcar(0)) ? 50 : 5; // 2 llamadas
    int a = 5;
    a = a > 3 ? a * 2 : -a;                 // 10
    return r + llamadas * 7 + a;            // 15 + 28 + 10 = 53
}
