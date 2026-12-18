// expect-error: print is only available
// xfail: HEAD accepts print on krumpyos
// targets: krumpyos
int main() {
    print("nope\n");
    return 0;
}
