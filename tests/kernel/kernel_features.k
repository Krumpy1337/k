const PAGE_SIZE = 0x1000;
const MASK_LOW = 0b1111_1111;
const FLAG_PRESENT = 0b0000_0001;
const FLAG_WRITE = 0b0000_0010;

packed struct Idtr {
    u16 limit;
    u64 base;
}

packed struct IdtEntry {
    u16 offset_low;
    u16 selector;
    u8 ist;
    u8 type_attr;
    u16 offset_mid;
    u32 offset_high;
    u32 zero;
}

align(4096) static u64 pml4[512];
static struct IdtEntry idt[256];
static u64 ticks;

int main() {
    assert(sizeof(struct Idtr) == 10);
    assert(sizeof(struct IdtEntry) == 16);
    assert(PAGE_SIZE == 4096);
    assert(MASK_LOW == 255);
    assert((FLAG_PRESENT | FLAG_WRITE) == 3);

    let pml4_addr = (u64)pml4;
    assert((pml4_addr & 0xFFF) == 0);

    pml4[0] = 0x2000 | FLAG_PRESENT | FLAG_WRITE;
    assert(pml4[0] == 0x2003);

    idt[32].offset_low = (u16)0x1234;
    idt[32].selector = (u16)0x08;
    idt[32].type_attr = (u8)0x8E;
    assert((int)idt[32].offset_low == 0x1234);
    assert((int)idt[32].selector == 0x08);
    assert((int)idt[32].type_attr == 0x8E);

    ticks = ticks + 7;
    assert(ticks == 7);

    print("kernel_features ok\n");
    return (int)ticks;
}
