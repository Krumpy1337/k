enum Irq {
    IRQ_TIMER = 32,
    IRQ_KBD,
    IRQ_COM1 = 36,
}

static u64 spinlock;

bool boom() {
    assert(false);
    return true;
}

int main() {
    assert(IRQ_TIMER == 32);
    assert(IRQ_KBD == 33);
    assert(IRQ_COM1 == 36);

    assert(17 % 5 == 2);
    assert(100 % 10 == 0);
    assert(!false);
    assert(!(1 == 2));

    // Short-circuit verification: boom() MUST NOT execute!
    assert((false && boom()) == false);
    assert((true || boom()) == true);
    assert((1 < 2) && (3 < 4));
    assert((1 > 2) || (3 < 4));

    // break & continue in loop
    let sum = 0;
    let i = 0;
    while (i < 20) {
        i = i + 1;
        if (i % 2 == 0) {
            continue;
        }
        if (i > 9) {
            break;
        }
        sum = sum + i;
    }
    // 1 + 3 + 5 + 7 + 9 = 25
    assert(sum == 25);

    // Hardware SMP / barrier / CPU intrinsics on real x86-64 CPU
    let t0 = rdtsc();
    mfence();
    lfence();
    sfence();
    let t1 = rdtsc();
    assert(t1 >= t0);
    assert(read_rsp() != 0);
    assert(cpuid_eax((u32)0) > (u32)0);

    // Atomic xchg64 & cmpxchg64 spinlock test
    let old1 = xchg64(&spinlock, (u64)1);
    assert(old1 == (u64)0);
    assert(spinlock == (u64)1);
    let old2 = cmpxchg64(&spinlock, (u64)0, (u64)2);
    assert(old2 == (u64)1);
    assert(spinlock == (u64)1);
    let old3 = cmpxchg64(&spinlock, (u64)1, (u64)0);
    assert(old3 == (u64)1);
    assert(spinlock == (u64)0);

    print("ops_and_smp ok\n");
    return sum;
}
