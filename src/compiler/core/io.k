extern int k_rt_reserve(int bytes); 
extern int k_rt_argc();
extern int k_rt_argv(int index, int buf, int cap);
extern int k_rt_read_file(int path, int path_len, int buf, int cap);
extern int k_rt_write_file(int path, int path_len, int buf, int len);
extern int k_rt_write(int fd, int buf, int len);
extern void k_rt_exit(int code);
extern int k_rt_dlopen(int name);
extern int k_rt_dlsym(int lib, int name);

struct Out {
    u8* bytes;
    int len;
    int cap;
    int fd;
    char* name;
}

struct Files {
    u64* path_start;
    u64* path_len;
    u64* source_start;
    u64* source_len;
    int len;
    int cap;
    u8* paths;
    int paths_len;
    int paths_cap;
    u8* bytes;
    int bytes_len;
    int bytes_cap;
}

void write_raw(int fd, int bytes, int count) {
    if (k_rt_write(fd, bytes, count) != count) {
        k_rt_exit(1);
    }
}

void write_text(int fd, char* text) {
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps = steps + 1;
        if ((int)text[steps - 1] == 0) {
            write_raw(fd, (int)text, steps - 1);
            return;
        }
    }
    fail_message();
}

void fail_message() {
    write_raw(2, (int)"error: message step limit 256 exceeded\n", 39);
    k_rt_exit(1);
}

int decimal_divisor(int value, int fuel) {
    let divisor = 1;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (divisor > value / 10) {
            return divisor;
        }
        divisor = divisor * 10;
    }
    fail_message();
    return divisor;
}

void write_decimal(int fd, int value, int fuel) {
    let digit = "0123456789";
    let divisor = decimal_divisor(value, fuel);
    let rest = value;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (divisor == 0) {
            return;
        }
        write_raw(fd, (int)digit + rest / divisor, 1);
        rest = rest - rest / divisor * divisor;
        divisor = divisor / 10;
    }
    fail_message();
}

void fail_limit(char* table, char* kind, int limit) {
    write_text(2, "error: ");
    write_text(2, table);
    write_text(2, kind);
    write_decimal(2, limit, limit_number_digits());
    write_text(2, " exceeded\n");
    k_rt_exit(1);
}

void fail_capacity(char* table, int cap) {
    fail_limit(table, " capacity ", cap);
}

void fail_steps(char* phase, int fuel) {
    fail_limit(phase, " step limit ", fuel);
}

void fail_read(u8* path, int path_len) {
    write_text(2, "error: cannot read ");
    write_raw(2, (int)path, path_len);
    write_text(2, "\n");
    k_rt_exit(1);
}

void out_init(struct Out* out, struct Arena* arena, int cap, int fd, char* name) {
    out.bytes = arena_bytes(arena, cap);
    out.len = 0;
    out.cap = cap;
    out.fd = fd;
    out.name = name;
}

void out_byte(struct Out* out, int value) {
    if (out.len >= out.cap) {
        fail_capacity(out.name, out.cap);
    }
    out.bytes[out.len] = (u8)value;
    out.len = out.len + 1;
}

void out_text(struct Out* out, char* text) {
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps = steps + 1;
        if ((int)text[steps - 1] == 0) {
            return;
        }
        out_byte(out, (int)text[steps - 1]);
    }
    fail_steps("output text", limit_message_bytes());
}

void out_span(struct Out* out, u8* bytes, int start, int end, int fuel) {
    let at = start;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at >= end) {
            return;
        }
        out_byte(out, (int)bytes[at]);
        at = at + 1;
    }
    fail_steps("output span", fuel);
}

void out_decimal(struct Out* out, int value) {
    let divisor = decimal_divisor(value, limit_number_digits());
    let rest = value;
    let steps = 0;
    while (steps < limit_number_digits()) {
        steps = steps + 1;
        if (divisor == 0) {
            return;
        }
        out_byte(out, 48 + rest / divisor);
        rest = rest - rest / divisor * divisor;
        divisor = divisor / 10;
    }
    fail_steps("output decimal", limit_number_digits());
}

void out_hex_byte(struct Out* out, int value) {
    let digits = "0123456789abcdef";
    out_byte(out, (int)digits[value / 16]);
    out_byte(out, (int)digits[value - value / 16 * 16]);
}

void out_flush(struct Out* out) {
    write_raw(out.fd, (int)out.bytes, out.len);
}

void out_signed(struct Out* out, int value) {
    if (value < 0 && 0 - value < 0) {
        out_text(out, "-9223372036854775808");
        return;
    }
    if (value < 0) {
        out_byte(out, 45);
        out_decimal(out, 0 - value);
        return;
    }
    out_decimal(out, value);
}

int out_write_file(struct Out* out, u8* path, int path_len) {
    return k_rt_write_file((int)path, path_len, (int)out.bytes, out.len);
}

void files_init(struct Files* files, struct Arena* arena) {
    files.cap = limit_source_files();
    files.len = 0;
    files.path_start = arena_words(arena, files.cap);
    files.path_len = arena_words(arena, files.cap);
    files.source_start = arena_words(arena, files.cap);
    files.source_len = arena_words(arena, files.cap);
    files.paths_cap = limit_path_bytes();
    files.paths_len = 0;
    files.paths = arena_bytes(arena, files.paths_cap);
    files.bytes_cap = limit_source_bytes();
    files.bytes_len = 0;
    files.bytes = arena_bytes(arena, files.bytes_cap);
}

int arg_load(struct Files* files, int index) {
    let free = files.paths_cap - files.paths_len;
    let count = k_rt_argv(index, (int)files.paths + files.paths_len, free);
    if (count < 0) {
        fail_capacity("path bytes", files.paths_cap);
    }
    return count;
}

bool arg_is(struct Files* files, int index, char* word) {
    let count = arg_load(files, index);
    return bytes_equal_text(files.paths, files.paths_len, count, word, count + 1);
}

bool bytes_equal_bytes(u8* a, int a0, u8* b, int b0, int count) {
    let at = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (at >= count) { return true; }
        if ((int)a[a0 + at] != (int)b[b0 + at]) { return false; }
        at += 1;
    }
    fail_steps("bytes eq", limit_message_bytes());
    return false;
}

bool file_has_path(struct Files* files, u8* path, int plen) {
    let i = 0;
    let steps = 0;
    while (steps < limit_source_files()) {
        steps += 1;
        if (i >= files.len) { return false; }
        if ((int)files.path_len[i] == plen) {
            if (bytes_equal_bytes(files.paths, (int)files.path_start[i], path, 0, plen)) {
                return true;
            }
        }
        i += 1;
    }
    fail_steps("file has path", limit_source_files());
    return false;
}

void io_copy_bytes(u8* dst, int d0, u8* src, int count) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= count) { return; }
        dst[d0 + i] = src[i];
        i += 1;
    }
    fail_steps("io copy bytes", limit_message_bytes());
}

int file_load_path(struct Files* files, u8* path, int plen) {
    if (file_has_path(files, path, plen)) { return 0; }
    if (files.len >= files.cap) { fail_capacity("source files", files.cap); }
    if (files.paths_len + plen >= files.paths_cap) { fail_capacity("path bytes", files.paths_cap); }
    let pstart = files.paths_len;
    io_copy_bytes(files.paths, pstart, path, plen);
    let free = files.bytes_cap - files.bytes_len;
    let target = (int)files.bytes + files.bytes_len;
    let read = k_rt_read_file((int)files.paths + pstart, plen, target, free);
    if (read < 0) { return -1; }
    let id = files.len;
    files.path_start[id] = (u64)pstart;
    files.path_len[id] = (u64)plen;
    files.source_start[id] = (u64)files.bytes_len;
    files.source_len[id] = (u64)read;
    files.paths_len = pstart + plen;
    files.bytes_len += read;
    files.len = id + 1;
    return id;
}

int file_load(struct Files* files, int index) {
    if (files.len >= files.cap) {
        fail_capacity("source files", files.cap);
    }
    let path = files.paths_len;
    let path_len = arg_load(files, index);
    let free = files.bytes_cap - files.bytes_len;
    let target = (int)files.bytes + files.bytes_len;
    let read = k_rt_read_file((int)files.paths + path, path_len, target, free);
    if (read < 0) {
        fail_read((u8*)((int)files.paths + path), path_len);
    }
    let id = files.len;
    files.path_start[id] = (u64)path;
    files.path_len[id] = (u64)path_len;
    files.source_start[id] = (u64)files.bytes_len;
    files.source_len[id] = (u64)read;
    files.paths_len = files.paths_len + path_len;
    files.bytes_len = files.bytes_len + read;
    files.len = id + 1;
    return id;
}

u8* file_source(struct Files* files, int id) {
    return (u8*)((int)files.bytes + (int)files.source_start[id]);
}

int file_length(struct Files* files, int id) {
    return (int)files.source_len[id];
}

bool bytes_equal_text(u8* bytes, int start, int count, char* text, int fuel) {
    let at = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at == count) {
            return (int)text[at] == 0;
        }
        if ((int)text[at] != (int)bytes[start + at]) {
            return false;
        }
        at = at + 1;
    }
    fail_steps("compare", fuel);
    return false;
}

bool bytes_equal_span(u8* a, int a_start, int a_len, u8* b, int b_start, int b_len, int fuel) {
    if (a_len != b_len) {
        return false;
    }
    let at = 0;
    let steps = 0;
    while (steps < fuel) {
        steps = steps + 1;
        if (at == a_len) {
            return true;
        }
        if ((int)a[a_start + at] != (int)b[b_start + at]) {
            return false;
        }
        at = at + 1;
    }
    fail_steps("compare span", fuel);
    return false;
}

bool span_is_text(struct Files* files, int file, int start, int end, char* text) {
    let len = end - start;
    return bytes_equal_text(file_source(files, file), start, len, text, len + 1);
}

bool span_equal(struct Files* files, int f1, int s1, int e1, int f2, int s2, int e2) {
    let len1 = e1 - s1;
    let len2 = e2 - s2;
    let b1 = file_source(files, f1);
    let b2 = file_source(files, f2);
    return bytes_equal_span(b1, s1, len1, b2, s2, len2, len1 + 1);
}
