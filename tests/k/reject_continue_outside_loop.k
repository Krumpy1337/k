// expect-error: continue outside a loop
int main() {
    let x = 1;
    switch (x) {
        case 1:
            continue;
    }
    return 0;
}
