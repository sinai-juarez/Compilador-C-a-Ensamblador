int suma(int a, int b) {
    return a + b;
}

int main() {
    int x = 5;
    int y = 10;
    // comentario
    if (x <= y) {
        x = suma(x, y);
    }
    return x;
}
