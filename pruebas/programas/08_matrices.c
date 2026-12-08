int m[3][3] = {{1, 2, 3}, {4, 5, 6}, {7, 8, 9}};

int traza(int a[][3], int n) {
    int t = 0;
    for (int i = 0; i < n; i++) t += a[i][i];
    return t;
}

int main() {
    int r[3][3];
    for (int i = 0; i < 3; i++)
        for (int j = 0; j < 3; j++) {
            r[i][j] = 0;
            for (int k = 0; k < 3; k++) r[i][j] += m[i][k] * m[k][j];
        }
    return (traza(r, 3) + traza(m, 3) + sizeof(m) + sizeof(int)) % 256;   // 261+15+36+4
}
