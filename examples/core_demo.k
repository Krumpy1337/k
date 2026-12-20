import "lib/core/slice.k";
import "lib/core/arena_pool.k";
import "lib/core/fmt.k";

extern int k_rt_write(int fd, int buf, int len);

static u8 demo_arena_buf[4096];

void demo_println(struct Fmt* f) {
    fmt_byte(f, (u8)10);
    let _w = k_rt_write(1, (int)f.buf, f.len);
}

int main() {
    struct FrameArena arena;
    farena_init(&arena, demo_arena_buf, 4096);

    let msg_buf = farena_alloc(&arena, 256);
    assert((int)msg_buf != 0);
    struct Fmt out;
    fmt_init(&out, msg_buf, 256);

    struct ByteSlice raw_s;
    struct ByteSlice s;
    slice_from_cstr(&raw_s, "  kOS / lib/core  \n");
    slice_trim_ascii(&s, &raw_s);
    assert(slice_eq_cstr(&s, "kOS / lib/core"));

    let pbytes = gpool_buffer_bytes(16, 8);
    let pbuf = farena_alloc(&arena, pbytes);
    struct GenPool pool;
    gpool_init(&pool, pbuf, pbytes, 16, 8);
    let h1 = gpool_alloc(&pool);
    assert(gpool_is_valid(&pool, h1));
    assert(gpool_free(&pool, h1));
    assert(!gpool_is_valid(&pool, h1));
    let h2 = gpool_alloc(&pool);
    assert(gpool_is_valid(&pool, h2));
    assert(h1 != h2);

    let u_buf = farena_alloc(&arena, 16);
    struct Fmt uf;
    fmt_init(&uf, u_buf, 16);
    fmt_utf8_encode(&uf, 955);
    struct ByteSlice us;
    fmt_slice(&uf, &us);
    let uidx = 0;
    assert(fmt_utf8_decode(&us, &uidx) == 955);

    fmt_str(&out, "core_demo OK: slice=");
    fmt_bytes(&out, s.ptr, s.len);
    fmt_str(&out, " h1=");
    fmt_hex_u64(&out, h1);
    fmt_str(&out, " h2=");
    fmt_hex_u64(&out, h2);
    fmt_str(&out, " arena_rem=");
    fmt_i64(&out, farena_remaining(&arena));
    demo_println(&out);
    return 0;
}
