int main() {
    int s = 0;
    int i;
    for (i = 0; i < 10; i++) s += i;          // 45
    i = 0;
    while (i < 5) { s += 2; i = i + 1; }      // 55
    do { s--; } while (s > 50);               // 50
    for (int k = 0; k < 100; k++) {
        if (k == 7) break;
        if (k % 2 == 0) continue;
        s += k;                               // 1+3+5 = 9 -> 59
    }
    return s;
}
