int main() {
    int a = 3, b = 7, c = 0;
    c = c * 2 + (a < b);
    c = c * 2 + (a > b);
    c = c * 2 + (a <= 3);
    c = c * 2 + (b >= 8);
    c = c * 2 + (a == 3);
    c = c * 2 + (a != 3);
    c = c * 2 + !a;
    c = c * 2 + (a && b);
    c = c * 2 + (0 || b);
    return c;              // 1 0 1 0 1 0 0 1 1 = 339 -> 83
}
