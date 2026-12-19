import "std/limits.k";

int str_len(char* s) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_str()) {
        steps += 1;
        if ((int)s[i] == 0) { return i; }
        i += 1;
    }
    assert(false);
    return i;
}

bool str_eq(char* a, char* b) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_str()) {
        steps += 1;
        let ca = (int)a[i];
        let cb = (int)b[i];
        if (ca != cb) { return false; }
        if (ca == 0) { return true; }
        i += 1;
    }
    assert(false);
    return false;
}

bool str_starts_with(char* s, char* pref) {
    let i = 0;
    let steps = 0;
    while (steps < limit_std_str()) {
        steps += 1;
        let cp = (int)pref[i];
        if (cp == 0) { return true; }
        if ((int)s[i] != cp) { return false; }
        i += 1;
    }
    assert(false);
    return false;
}
