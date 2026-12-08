// switch con caída (fall-through), default, break dentro de ciclo y continue
int clasificar(int x) {
    int r = 0;
    switch (x % 5) {
        case 0: r = 10; break;
        case 1:
        case 2: r = 20;          // 1 y 2 comparten código
        case 3: r = r + 3; break; // 2 cae a 3
        default: r = -1;
    }
    return r;
}

int main() {
    int suma = 0;
    for (int i = 0; i < 12; i++) {
        switch (i) {
            case 7: continue;    // continue sale del switch y sigue el for
            case 'A': suma += 1000; break;
        }
        suma += clasificar(i);
    }
    switch (suma) { }            // switch vacío
    return suma & 0xFF;
}
