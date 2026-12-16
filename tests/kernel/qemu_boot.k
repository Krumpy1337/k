const COM1 = 0x3F8;
const QEMU_EXIT = 0xF4;

enum BootFlag {
    BOOT_OK = 0x10,
    IRQ_BASE = 32,
}

packed struct Idtr {
    u16 limit;
    u64 base;
}

align(4096) static u64 kernel_pml4[512];
static u64 boot_lock;

void serial_init() {
    outb((u16)(COM1 + 1), (u8)0x00);
    outb((u16)(COM1 + 3), (u8)0x80);
    outb((u16)(COM1 + 0), (u8)0x03);
    outb((u16)(COM1 + 1), (u8)0x00);
    outb((u16)(COM1 + 3), (u8)0x03);
}

void run_kernel_checks() {
    assert(sizeof(struct Idtr) == 10);
    assert(((u64)kernel_pml4 & 0xFFF) == 0);
    assert(IRQ_BASE == 32);
    assert(17 % 5 == 2);
    assert(!false && (1 < 2));

    let t0 = rdtsc();
    mfence();
    lfence();
    sfence();
    let t1 = rdtsc();
    assert(t1 >= t0);
    assert(read_cr0() != 0);
    assert(read_rsp() != 0);
    assert(cpuid_eax((u32)0) > (u32)0);

    let old = xchg64(&boot_lock, (u64)1);
    assert(old == (u64)0);
    let prev = cmpxchg64(&boot_lock, (u64)1, (u64)0);
    assert(prev == (u64)1);
    assert(boot_lock == (u64)0);
}

void kmain() {
    cli();
    serial_init();
    print("KrumpyOS pure-K kernel booted in 64-bit Long Mode!\n");
    run_kernel_checks();
    print("ALL KERNEL CHECKS PASSED!\n");
    outb((u16)QEMU_EXIT, (u8)BOOT_OK);
    hlt();
}
