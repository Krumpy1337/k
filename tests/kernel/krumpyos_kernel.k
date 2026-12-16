const COM1 = 0x3F8;
const VGA_BASE = 0xB8000;

packed struct DescPtr {
    u16 limit;
    u64 base;
}

align(4096) static u64 kernel_pml4[512];
static u64 irq_count;

interrupt void irq_timer() {
    irq_count = irq_count + 1;
    outb((u16)0x20, (u8)0x20);
}

void serial_putc(u8 ch) {
    outb((u16)COM1, ch);
}

void kmain() {
    cli();
    struct DescPtr gdtr;
    gdtr.limit = (u16)0x27;
    gdtr.base = (u64)kernel_pml4;
    lgdt(&gdtr);
    lidt(&gdtr);
    let cr0 = read_cr0();
    assert(cr0 != 0);
    let vga = (volatile u16*)VGA_BASE;
    vga[0] = (u16)0x0F4B;
    serial_putc((u8)75);
    print("KrumpyOS boot ok\n");
    sti();
    hlt();
}
