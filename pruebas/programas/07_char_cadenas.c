char saludo[] = "Hola mundo";
char *otro = "abc";

int longitud(char *s) {
    int n = 0;
    while (s[n] != '\0') n++;
    return n;
}

int main() {
    char c = 127;
    char buf[6] = "xy";
    c = c + 1;                 // desborda a -128
    buf[2] = 'z';
    int r = longitud(saludo) + longitud(otro) + longitud(buf);  // 10 + 3 + 3
    r += (c == -128);          // 17
    r += saludo[0] + otro[2];  // 17 + 72 + 99 = 188
    return r;
}
