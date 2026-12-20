u32 sha256_k_lo(int i) {
    if (i == 0) { return (u32)0x428a2f98; }
    if (i == 1) { return (u32)0x71374491; }
    if (i == 2) { return (u32)0xb5c0fbcf; }
    if (i == 3) { return (u32)0xe9b5dba5; }
    if (i == 4) { return (u32)0x3956c25b; }
    if (i == 5) { return (u32)0x59f111f1; }
    if (i == 6) { return (u32)0x923f82a4; }
    if (i == 7) { return (u32)0xab1c5ed5; }
    if (i == 8) { return (u32)0xd807aa98; }
    if (i == 9) { return (u32)0x12835b01; }
    if (i == 10) { return (u32)0x243185be; }
    if (i == 11) { return (u32)0x550c7dc3; }
    if (i == 12) { return (u32)0x72be5d74; }
    if (i == 13) { return (u32)0x80deb1fe; }
    if (i == 14) { return (u32)0x9bdc06a7; }
    if (i == 15) { return (u32)0xc19bf174; }
    if (i == 16) { return (u32)0xe49b69c1; }
    if (i == 17) { return (u32)0xefbe4786; }
    if (i == 18) { return (u32)0x0fc19dc6; }
    if (i == 19) { return (u32)0x240ca1cc; }
    if (i == 20) { return (u32)0x2de92c6f; }
    if (i == 21) { return (u32)0x4a7484aa; }
    if (i == 22) { return (u32)0x5cb0a9dc; }
    if (i == 23) { return (u32)0x76f988da; }
    if (i == 24) { return (u32)0x983e5152; }
    if (i == 25) { return (u32)0xa831c66d; }
    if (i == 26) { return (u32)0xb00327c8; }
    if (i == 27) { return (u32)0xbf597fc7; }
    if (i == 28) { return (u32)0xc6e00bf3; }
    if (i == 29) { return (u32)0xd5a79147; }
    if (i == 30) { return (u32)0x06ca6351; }
    return (u32)0x14292967;
}

u32 sha256_k_hi(int i) {
    if (i == 32) { return (u32)0x27b70a85; }
    if (i == 33) { return (u32)0x2e1b2138; }
    if (i == 34) { return (u32)0x4d2c6dfc; }
    if (i == 35) { return (u32)0x53380d13; }
    if (i == 36) { return (u32)0x650a7354; }
    if (i == 37) { return (u32)0x766a0abb; }
    if (i == 38) { return (u32)0x81c2c92e; }
    if (i == 39) { return (u32)0x92722c85; }
    if (i == 40) { return (u32)0xa2bfe8a1; }
    if (i == 41) { return (u32)0xa81a664b; }
    if (i == 42) { return (u32)0xc24b8b70; }
    if (i == 43) { return (u32)0xc76c51a3; }
    if (i == 44) { return (u32)0xd192e819; }
    if (i == 45) { return (u32)0xd6990624; }
    if (i == 46) { return (u32)0xf40e3585; }
    if (i == 47) { return (u32)0x106aa070; }
    if (i == 48) { return (u32)0x19a4c116; }
    if (i == 49) { return (u32)0x1e376c08; }
    if (i == 50) { return (u32)0x2748774c; }
    if (i == 51) { return (u32)0x34b0bcb5; }
    if (i == 52) { return (u32)0x391c0cb3; }
    if (i == 53) { return (u32)0x4ed8aa4a; }
    if (i == 54) { return (u32)0x5b9cca4f; }
    if (i == 55) { return (u32)0x682e6ff3; }
    if (i == 56) { return (u32)0x748f82ee; }
    if (i == 57) { return (u32)0x78a5636f; }
    if (i == 58) { return (u32)0x84c87814; }
    if (i == 59) { return (u32)0x8cc70208; }
    if (i == 60) { return (u32)0x90befffa; }
    if (i == 61) { return (u32)0xa4506ceb; }
    if (i == 62) { return (u32)0xbef9a3f7; }
    return (u32)0xc67178f2;
}

u32 sha256_k(int i) {
    if (i < 32) { return sha256_k_lo(i); }
    return sha256_k_hi(i);
}

u32 sha256_shr(u32 x, int n) {
    let m = (u32)0x7FFFFFFF >> (u32)(n - 1);
    return (x >> (u32)n) & m;
}

u32 sha256_rotr(u32 x, int n) {
    return sha256_shr(x, n) | (x << (u32)(32 - n));
}

u32 sha256_be32(u8* buf, int off) {
    let b0 = (u32)buf[off] << (u32)24;
    let b1 = (u32)buf[off + 1] << (u32)16;
    let b2 = (u32)buf[off + 2] << (u32)8;
    let b3 = (u32)buf[off + 3];
    return b0 | b1 | b2 | b3;
}

void sha256_put_be32(u8* buf, int off, u32 v) {
    buf[off] = (u8)((int)sha256_shr(v, 24) & 255);
    buf[off + 1] = (u8)((int)sha256_shr(v, 16) & 255);
    buf[off + 2] = (u8)((int)sha256_shr(v, 8) & 255);
    buf[off + 3] = (u8)((int)v & 255);
}

void sha256_expand_w(u64* w, u8* blk, int off) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= 64) { return; }
        if (i < 16) {
            w[i] = (u64)sha256_be32(blk, off + i * 4);
        } else {
            let x = (u32)w[i - 15];
            let s0 = sha256_rotr(x, 7) ^ sha256_rotr(x, 18) ^ sha256_shr(x, 3);
            let y = (u32)w[i - 2];
            let s1 = sha256_rotr(y, 17) ^ sha256_rotr(y, 19) ^ sha256_shr(y, 10);
            w[i] = (u64)((u32)w[i - 16] + s0 + (u32)w[i - 7] + s1);
        }
        i += 1;
    }
    fail_steps("sha256 expand", limit_message_bytes());
}

void sha256_rounds(u64* v, u64* w) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= 64) { return; }
        let e = (u32)v[4];
        let s1 = sha256_rotr(e, 6) ^ sha256_rotr(e, 11) ^ sha256_rotr(e, 25);
        let ch = (e & (u32)v[5]) ^ ((e ^ (u32)0xFFFFFFFF) & (u32)v[6]);
        let t1 = (u32)v[7] + s1 + ch + sha256_k(i) + (u32)w[i];
        let a = (u32)v[0];
        let s0 = sha256_rotr(a, 2) ^ sha256_rotr(a, 13) ^ sha256_rotr(a, 22);
        let maj = (a & (u32)v[1]) ^ (a & (u32)v[2]) ^ ((u32)v[1] & (u32)v[2]);
        let t2 = s0 + maj;
        v[7] = v[6]; v[6] = v[5]; v[5] = v[4];
        v[4] = (u64)((u32)v[3] + t1);
        v[3] = v[2]; v[2] = v[1]; v[1] = v[0];
        v[0] = (u64)(t1 + t2);
        i += 1;
    }
    fail_steps("sha256 rounds", limit_message_bytes());
}

void sha256_compress(u64* h, u64* v, u64* w, u8* blk, int off) {
    sha256_expand_w(w, blk, off);
    let i = 0;
    let steps = 0;
    while (steps < limit_ptr_depth()) {
        steps += 1;
        if (i >= 8) {
            sha256_rounds(v, w);
            h[0] = (u64)((u32)h[0] + (u32)v[0]);
            h[1] = (u64)((u32)h[1] + (u32)v[1]);
            h[2] = (u64)((u32)h[2] + (u32)v[2]);
            h[3] = (u64)((u32)h[3] + (u32)v[3]);
            h[4] = (u64)((u32)h[4] + (u32)v[4]);
            h[5] = (u64)((u32)h[5] + (u32)v[5]);
            h[6] = (u64)((u32)h[6] + (u32)v[6]);
            h[7] = (u64)((u32)h[7] + (u32)v[7]);
            return;
        }
        v[i] = h[i];
        i += 1;
    }
    fail_steps("sha256 copy", limit_ptr_depth());
}

void sha256_pad_4k(u8* pad, int total_len) {
    let i = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (i >= 64) {
            pad[0] = (u8)128;
            let bits = (u64)total_len * (u64)8;
            sha256_put_be32(pad, 56, (u32)(bits >> (u64)32));
            sha256_put_be32(pad, 60, (u32)(bits & (u64)0xFFFFFFFF));
            return;
        }
        pad[i] = (u8)0;
        i += 1;
    }
    fail_steps("sha256 pad", limit_message_bytes());
}

void sha256_page_4k(u8* data, int off, u64* scratch, u8* pad, u8* digest) {
    let h = scratch;
    let v = (u64*)((int)scratch + 64);
    let w = (u64*)((int)scratch + 128);
    h[0] = (u64)0x6a09e667; h[1] = (u64)0xbb67ae85;
    h[2] = (u64)0x3c6ef372; h[3] = (u64)0xa54ff53a;
    h[4] = (u64)0x510e527f; h[5] = (u64)0x9b05688c;
    h[6] = (u64)0x1f83d9ab; h[7] = (u64)0x5be0cd19;
    let b = 0;
    let steps = 0;
    while (steps < limit_message_bytes()) {
        steps += 1;
        if (b >= 64) {
            sha256_pad_4k(pad, 4096);
            sha256_compress(h, v, w, pad, 0);
            sha256_put_be32(digest, 0, (u32)h[0]);
            sha256_put_be32(digest, 4, (u32)h[1]);
            sha256_put_be32(digest, 8, (u32)h[2]);
            sha256_put_be32(digest, 12, (u32)h[3]);
            sha256_put_be32(digest, 16, (u32)h[4]);
            sha256_put_be32(digest, 20, (u32)h[5]);
            sha256_put_be32(digest, 24, (u32)h[6]);
            sha256_put_be32(digest, 28, (u32)h[7]);
            return;
        }
        sha256_compress(h, v, w, data, off + b * 64);
        b += 1;
    }
    fail_steps("sha256 page", limit_message_bytes());
}
