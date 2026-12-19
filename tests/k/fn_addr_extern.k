// expect-error: cannot take the address of extern function
extern int k_ext_probe(int a);

int main() {
    let f = k_ext_probe;
    return (int)call_fn(f, 1);
}
