void intercambiar(int *a, int *b) {
    int t = *a;
    *a = *b;
    *b = t;
}

int suma_arr(int *p, int n) {
    int s = 0;
    int *fin = p + n;
    while (p < fin) s += *p++;
    return s;
}

int main() {
    int x = 3, y = 40;
    int arr[4] = {1, 2, 3, 4};
    int *q = &arr[1];
    intercambiar(&x, &y);
    *q = 20;
    q[1] += 5;               // arr = 1 20 8 4
    return x - y + suma_arr(arr, 4) + (int)(&arr[3] - &arr[0]);  // 40-3+33+3 = 73
}
