// expect-error: unknown string escape `\113`
int main() {
    let text = "a\q";
    return 0;
}
