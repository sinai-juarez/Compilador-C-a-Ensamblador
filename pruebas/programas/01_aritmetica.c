int main() {
    int a = 17, b = 5;
    int r = 0;
    r = r + a + b;          // 22
    r = r + a - b;          // 34
    r = r + a * b;          // 119
    r = r + a / b;          // 122
    r = r + a % b;          // 124
    r = r + (-a) / b;       // 121  (trunca hacia cero)
    r = r + (-a) % b;       // 119
    r = r + (a & b) + (a | b) + (a ^ b); // 1 + 21 + 20 = 161
    r = r + (a << 2) - (a >> 1);         // 161 + 68 - 8 = 221
    r = r + ~b + 1;         // 216
    return r % 256;
}
