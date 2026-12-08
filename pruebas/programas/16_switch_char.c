#define N 6
static short contar(const char *s) {
    short vocales = 0;
    for (int i = 0; s[i] != '\0'; i++) {
        switch (s[i]) {
            case 'a': case 'e': case 'i': case 'o': case 'u':
                vocales++;
                break;
            case ' ':
                break;
            default:
                vocales += 0;
        }
    }
    return vocales;
}

int main() {
    char texto[] = "hola procesador segmentado";
    int v[N] = {3, 1, 4, 1, 5, 9};
    int s = 0;
    for (int i = 0; i < N; i++)
        switch (v[i]) {
            case 1: s += 100; break;
            case 9: s += 7; break;
            default: s += v[i];
        }
    return contar(texto) * 10 + s;
}
