int combinar(int a, int b, int c, int d) {
    return a * 1000 + b * 100 + c * 10 + d;
}

int main() {
    int v = combinar(1, 2, 3, 4);           // 1234
    int w = combinar(v % 10, 9, combinar(0, 0, 0, 7), 1);  // 4000+900+70+1
    return (v + w) % 256;                   // 6205 % 256 = 61
}
