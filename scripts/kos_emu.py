import argparse
import errno
import os
import struct
import sys
import time

EXIT_RUNNER_ERROR = 125
EXIT_NO_PACKAGES = 3

try:
    import capstone
    import unicorn
    from unicorn import arm64_const, x86_const
except ImportError as missing:
    print(f"emulator runner: Python package not found: {missing.name}", file=sys.stderr)
    sys.exit(EXIT_NO_PACKAGES)

PAGE = 4096
MASK64 = (1 << 64) - 1
STACK_TOP = 0x7FF0000000
STACK_BYTES = 8 << 20
ARGS_BASE = 0x7FF8000000
MMAP_BASE = 0x4000000000
MMAP_LIMIT = 1 << 30
BRK_LIMIT = 64 << 20
IO_CHUNK = 1 << 20

EM_X86_64 = 62
EM_AARCH64 = 183
PF_X, PF_W, PF_R = 1, 2, 4

OPEN_FLAGS = 0o3 | os.O_CREAT | os.O_EXCL | os.O_TRUNC | os.O_APPEND


class RunnerError(Exception):
    pass


def signed(value):
    return value - (1 << 64) if value >> 63 else value


def page_down(value):
    return value & ~(PAGE - 1)


def page_up(value):
    return page_down(value + PAGE - 1)


class X86Cpu:
    ARGS = ("RDI", "RSI", "RDX", "R10", "R8", "R9")

    def __init__(self):
        self.uc = unicorn.Uc(unicorn.UC_ARCH_X86, unicorn.UC_MODE_64)
        self.args = [getattr(x86_const, f"UC_X86_REG_{name}") for name in self.ARGS]
        self.number = self.result = x86_const.UC_X86_REG_RAX
        self.sp = x86_const.UC_X86_REG_RSP
        self.pc = x86_const.UC_X86_REG_RIP

    def hook_syscall(self, callback):
        def on_syscall(uc, _user):
            # The CPU overwrites rcx and r11 on a real syscall.
            uc.reg_write(x86_const.UC_X86_REG_RCX, uc.reg_read(self.pc) + 2)
            uc.reg_write(x86_const.UC_X86_REG_R11, uc.reg_read(x86_const.UC_X86_REG_EFLAGS))
            callback()

        self.uc.hook_add(unicorn.UC_HOOK_INSN, on_syscall, None, 1, 0,
                         x86_const.UC_X86_INS_SYSCALL)


class Arm64Cpu:
    SVC = 2

    def __init__(self):
        self.uc = unicorn.Uc(unicorn.UC_ARCH_ARM64, unicorn.UC_MODE_ARM)
        self.args = [getattr(arm64_const, f"UC_ARM64_REG_X{i}") for i in range(6)]
        self.number = arm64_const.UC_ARM64_REG_X8
        self.result = arm64_const.UC_ARM64_REG_X0
        self.sp = arm64_const.UC_ARM64_REG_SP
        self.pc = arm64_const.UC_ARM64_REG_PC

    def hook_syscall(self, callback):
        def on_interrupt(uc, number, _user):
            if number != self.SVC:
                callback(f"CPU exception {number}")
            elif uc.reg_read(self.sp) & 15:
                callback("sp is not 16-byte aligned at svc")
            else:
                callback()

        self.uc.hook_add(unicorn.UC_HOOK_INTR, on_interrupt)


CPUS = {EM_X86_64: X86Cpu, EM_AARCH64: Arm64Cpu}


class Segment:
    def __init__(self, flags, offset, vaddr, filesz, memsz):
        self.flags = flags
        self.offset = offset
        self.vaddr = vaddr
        self.filesz = filesz
        self.memsz = memsz
        self.end = vaddr + memsz


class Elf64:
    def __init__(self, data):
        if data[:5] != b"\x7fELF\x02":
            raise RunnerError("not an ELF64 file")
        self.machine = struct.unpack_from("<H", data, 18)[0]
        if self.machine not in CPUS:
            raise RunnerError(f"unsupported ELF machine {self.machine}")
        self.entry = struct.unpack_from("<Q", data, 24)[0]
        phoff = struct.unpack_from("<Q", data, 32)[0]
        phentsize, phnum = struct.unpack_from("<HH", data, 54)
        self.header_end = phoff + phentsize * phnum
        self.segments = []
        for i in range(phnum):
            kind, flags, offset, vaddr, _paddr, filesz, memsz, _align = struct.unpack_from(
                "<IIQQQQQQ", data, phoff + i * phentsize)
            if kind == 1 and memsz > 0:
                self.segments.append(Segment(flags, offset, vaddr, filesz, memsz))
        self.segments.sort(key=lambda seg: seg.vaddr)
        self.check_layout(len(data))

    def check_layout(self, file_size):
        for seg in self.segments:
            if seg.filesz > seg.memsz or (seg.filesz and seg.offset + seg.filesz > file_size):
                raise RunnerError(f"segment at {seg.vaddr:#x} has bad sizes")
            if seg.filesz and (seg.offset - seg.vaddr) % PAGE:
                raise RunnerError(f"segment at {seg.vaddr:#x}: file offset and address "
                                  "differ modulo 4096")
        for low, high in zip(self.segments, self.segments[1:]):
            if low.end > high.vaddr:
                raise RunnerError(f"segments overlap: {low.vaddr:#x}..{low.end:#x} "
                                  f"and {high.vaddr:#x}..{high.end:#x}")


class Files:
    def __init__(self, root):
        self.root = os.path.realpath(root) if root else None
        self.fds = {0: 0, 1: 1, 2: 2}

    def host_path(self, path):
        if self.root is None:
            return None
        full = os.path.realpath(os.path.join(self.root, path.lstrip("/")))
        inside = full == self.root or full.startswith(self.root.rstrip("/") + "/")
        return full if inside else None

    def open(self, path, flags):
        if flags & ~OPEN_FLAGS:
            raise RunnerError(f"unsupported open flags {flags}")
        host = self.host_path(path)
        if host is None:
            return -errno.EACCES
        host_fd = os.open(host, flags | os.O_CLOEXEC, 0o755)
        guest_fd = next(i for i in range(len(self.fds) + 1) if i not in self.fds)
        self.fds[guest_fd] = host_fd
        return guest_fd

    def close(self, fd):
        host_fd = self.host(fd)
        del self.fds[fd]
        if host_fd > 2:
            os.close(host_fd)
        return 0

    def host(self, fd):
        if fd not in self.fds:
            raise OSError(errno.EBADF, "bad fd")
        return self.fds[fd]


class Machine:
    def __init__(self, data, argv, options):
        self.elf = Elf64(data)
        self.cpu = CPUS[self.elf.machine]()
        self.uc = self.cpu.uc
        self.options = options
        self.files = Files(options.dir)
        self.regions = []
        self.mmap_next = MMAP_BASE
        self.ticks = options.ticks
        self.polls = list(options.poll)
        self.exit_code = None
        self.error = None
        self.log = open(options.log, "w", encoding="utf-8") if options.log else None
        self.load(data)
        self.brk_start = self.brk_mapped = self.brk = page_up(self.elf.segments[-1].end)
        self.setup_stack(argv)
        self.calls = self.syscall_table()
        self.cpu.hook_syscall(self.on_syscall)

    def map(self, start, size, prot):
        self.uc.mem_map(start, size, prot)
        self.regions.append((start, start + size, prot))

    def load(self, data):
        pages = {}
        for seg in self.elf.segments:
            for page in range(page_down(seg.vaddr), page_up(seg.end), PAGE):
                pages[page] = pages.get(page, 0) | self.prot(seg.flags)
        run_start = run_end = run_prot = None
        for page in sorted(pages):
            if page == run_end and pages[page] == run_prot:
                run_end += PAGE
                continue
            if run_start is not None:
                self.map(run_start, run_end - run_start, run_prot)
            run_start, run_end, run_prot = page, page + PAGE, pages[page]
        self.map(run_start, run_end - run_start, run_prot)
        for seg in self.elf.segments:
            self.uc.mem_write(seg.vaddr, data[seg.offset:seg.offset + seg.filesz])

    @staticmethod
    def prot(flags):
        prot = unicorn.UC_PROT_NONE
        if flags & PF_R:
            prot |= unicorn.UC_PROT_READ
        if flags & PF_W:
            prot |= unicorn.UC_PROT_WRITE
        if flags & PF_X:
            prot |= unicorn.UC_PROT_EXEC
        return prot

    def setup_stack(self, argv):
        rw = unicorn.UC_PROT_READ | unicorn.UC_PROT_WRITE
        self.map(STACK_TOP - STACK_BYTES, STACK_BYTES, rw)
        strings = b""
        words = [len(argv)]
        for arg in argv:
            words.append(ARGS_BASE + len(strings))
            strings += os.fsencode(arg) + b"\0"
        words.append(0)
        if self.options.mode == "linux":
            words += [0, 0, 0]
        self.map(ARGS_BASE, page_up(len(strings) + 1), rw)
        self.uc.mem_write(ARGS_BASE, strings)
        sp = (STACK_TOP - 8 * len(words)) & ~15
        self.uc.mem_write(sp, struct.pack(f"<{len(words)}Q", *words))
        self.uc.reg_write(self.cpu.sp, sp)

    def run(self):
        timeout = int(self.options.timeout * 1_000_000)
        started = time.monotonic()
        try:
            self.uc.emu_start(self.elf.entry, 0, timeout=timeout)
        except unicorn.UcError as fault:
            if self.error is None:
                self.error = f"CPU fault: {fault}"
        if self.exit_code is None and self.error is None:
            if time.monotonic() - started >= self.options.timeout:
                self.error = f"timed out after {self.options.timeout:g} s"
            else:
                self.error = "the CPU stopped without an exit call"
        if self.error is not None:
            self.error += f" (pc {self.uc.reg_read(self.cpu.pc):#x})"
        self.note(f"error {self.error}" if self.error else f"exit {self.exit_code}")
        if self.log:
            self.log.close()
        if self.error is not None:
            raise RunnerError(self.error)
        return self.exit_code

    def note(self, line):
        if self.log:
            self.log.write(line + "\n")

    def on_syscall(self, problem=None):
        if self.exit_code is not None or self.error is not None:
            return
        try:
            if problem:
                raise RunnerError(problem)
            self.dispatch()
        except RunnerError as stop:
            self.error = str(stop)
        except Exception as bug:
            self.error = f"internal error: {bug!r}"
        if self.exit_code is not None or self.error is not None:
            self.uc.emu_stop()

    def dispatch(self):
        number = signed(self.uc.reg_read(self.cpu.number))
        args = [signed(self.uc.reg_read(reg)) for reg in self.cpu.args]
        self.note("syscall " + " ".join(str(value) for value in [number, *args]))
        handler = self.calls.get(number)
        if handler is None:
            raise RunnerError(f"unknown syscall {number}")
        try:
            result = handler(*args)
        except OSError as failed:
            result = -failed.errno
        self.uc.reg_write(self.cpu.result, result & MASK64)

    def syscall_table(self):
        if self.options.mode == "kos":
            table = {
                0: self.sys_read, 1: self.sys_write, 2: self.sys_open, 3: self.sys_close,
                8: self.sys_lseek, 9: self.sys_mmap, 12: self.sys_brk, 24: self.sys_yield,
                39: lambda *_: 1, 60: self.sys_exit, 100: lambda *_: self.ticks,
                200: lambda *_: self.options.fb, 201: lambda *_: 0, 202: lambda *_: 0,
                203: self.sys_poll, 210: lambda *_: self.options.win, 211: lambda *_: 0,
                212: self.sys_poll, 213: lambda *_: 0,
            }
            if self.elf.machine == EM_AARCH64:
                table.update({93: self.sys_exit, 94: self.sys_exit})
            return table
        if self.elf.machine == EM_X86_64:
            return {
                0: self.sys_read, 1: self.sys_write, 3: self.sys_close, 9: self.sys_mmap,
                35: self.sys_nanosleep, 228: self.sys_clock_gettime, 231: self.sys_exit,
                257: self.sys_openat,
            }
        return {
            56: self.sys_openat, 57: self.sys_close, 63: self.sys_read, 64: self.sys_write,
            93: self.sys_exit, 222: self.sys_mmap,
        }

    def check_buffer(self, start, size, need):
        at = start
        while at < start + size:
            region = next((r for r in self.regions if r[0] <= at < r[1] and r[2] & need), None)
            if region is None:
                raise OSError(errno.EFAULT, "bad buffer")
            at = region[1]

    def read_guest(self, start, size):
        self.check_buffer(start, size, unicorn.UC_PROT_READ)
        return bytes(self.uc.mem_read(start, size))

    def write_guest(self, start, data):
        self.check_buffer(start, len(data), unicorn.UC_PROT_WRITE)
        self.uc.mem_write(start, data)

    def guest_path(self, start):
        path = b""
        while len(path) < PAGE:
            byte = self.read_guest(start + len(path), 1)
            if byte == b"\0":
                return os.fsdecode(path)
            path += byte
        raise OSError(errno.ENAMETOOLONG, "path too long")

    def sys_read(self, fd, buffer, size, *_):
        host_fd = self.files.host(fd)
        if size < 0:
            return -errno.EINVAL
        self.check_buffer(buffer, size, unicorn.UC_PROT_WRITE)
        data = os.read(host_fd, min(size, IO_CHUNK))
        self.write_guest(buffer, data)
        return len(data)

    def sys_write(self, fd, buffer, size, *_):
        host_fd = self.files.host(fd)
        if size < 0:
            return -errno.EINVAL
        return os.write(host_fd, self.read_guest(buffer, min(size, IO_CHUNK)))

    def sys_open(self, path, flags, *_):
        return self.files.open(self.guest_path(path), flags)

    def sys_openat(self, dirfd, path, flags, *_):
        if dirfd != -100:
            raise RunnerError(f"unsupported openat directory fd {dirfd}")
        return self.files.open(self.guest_path(path), flags)

    def sys_close(self, fd, *_):
        return self.files.close(fd)

    def sys_lseek(self, fd, offset, whence, *_):
        return os.lseek(self.files.host(fd), offset, whence)

    def sys_mmap(self, addr, size, prot, flags, fd, offset):
        if (addr, prot, flags, fd) != (0, 3, 34, -1):
            raise RunnerError(f"unsupported mmap addr={addr} prot={prot} flags={flags} fd={fd}")
        if size <= 0 or offset % PAGE:
            return -errno.EINVAL
        size = page_up(size)
        if self.mmap_next + size > MMAP_BASE + MMAP_LIMIT:
            return -errno.ENOMEM
        start = self.mmap_next
        self.map(start, size, unicorn.UC_PROT_READ | unicorn.UC_PROT_WRITE)
        self.mmap_next += size + PAGE
        return start

    def sys_brk(self, addr, *_):
        if self.brk_start <= addr <= self.brk_start + BRK_LIMIT:
            if page_up(addr) > self.brk_mapped:
                self.map(self.brk_mapped, page_up(addr) - self.brk_mapped,
                         unicorn.UC_PROT_READ | unicorn.UC_PROT_WRITE)
                self.brk_mapped = page_up(addr)
            self.brk = addr
        return self.brk

    def sys_yield(self, *_):
        self.ticks += self.options.tick_step
        return 0

    def sys_poll(self, *_):
        return self.polls.pop(0) if len(self.polls) > 1 else self.polls[0]

    def sys_nanosleep(self, request, *_):
        seconds, nanos = struct.unpack("<qq", self.read_guest(request, 16))
        if seconds < 0 or not 0 <= nanos < 1_000_000_000:
            return -errno.EINVAL
        time.sleep(seconds + nanos / 1e9)
        return 0

    def sys_clock_gettime(self, clock, buffer, *_):
        self.write_guest(buffer, struct.pack("<qq", *divmod(time.clock_gettime_ns(clock),
                                                            1_000_000_000)))
        return 0

    def sys_exit(self, code, *_):
        self.exit_code = code & 255
        return 0


def elf_code(data):
    is64 = data[4] == 2
    if is64:
        phoff = struct.unpack_from("<Q", data, 32)[0]
        machine_at, count_at, entry = 18, 54, "<IIQQQQ"
    else:
        phoff = struct.unpack_from("<I", data, 28)[0]
        machine_at, count_at, entry = 18, 42, "<IIIIIII"
    machine = struct.unpack_from("<H", data, machine_at)[0]
    phentsize, phnum = struct.unpack_from("<HH", data, count_at)
    header_end = phoff + phentsize * phnum
    for i in range(phnum):
        fields = struct.unpack_from(entry, data, phoff + i * phentsize)
        flags, offset, filesz = (fields[1], fields[2], fields[5]) if is64 else (
            fields[6], fields[1], fields[4])
        if fields[0] == 1 and flags & PF_X:
            yield machine == EM_AARCH64, data[max(offset, header_end):offset + filesz]


def pe_code(data):
    pe = struct.unpack_from("<I", data, 60)[0]
    machine, sections = struct.unpack_from("<HH", data, pe + 4)
    table = pe + 24 + struct.unpack_from("<H", data, pe + 20)[0]
    for i in range(sections):
        at = table + i * 40
        size, offset = struct.unpack_from("<II", data, at + 16)
        if struct.unpack_from("<I", data, at + 36)[0] & 0x20000000:
            yield machine == 0xAA64, data[offset:offset + size]


def macho_code(data):
    at = 32
    for _ in range(struct.unpack_from("<I", data, 16)[0]):
        command, size = struct.unpack_from("<II", data, at)
        if command == 0x19:
            for i in range(struct.unpack_from("<I", data, at + 64)[0]):
                section = at + 72 + i * 80
                if data[section:section + 16].rstrip(b"\0") == b"__text":
                    length, offset = struct.unpack_from("<QI", data, section + 40)
                    yield True, data[offset:offset + length]
        at += size


def code_blocks(data):
    if data[:4] == b"\x7fELF":
        return elf_code(data)
    if data[:2] == b"MZ":
        return pe_code(data)
    if data[:4] == b"\xcf\xfa\xed\xfe":
        return macho_code(data)
    raise RunnerError("unknown executable format")


def mnemonics(data):
    found = set()
    for is_arm64, code in code_blocks(data):
        if is_arm64:
            decoder = capstone.Cs(capstone.CS_ARCH_ARM64, capstone.CS_MODE_ARM)
        else:
            decoder = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
            code = code.lstrip(b"\0")
        decoder.skipdata = True
        found.update(insn[2] for insn in decoder.disasm_lite(code, 0))
    found.discard(".byte")
    return sorted(found)


def check_fp():
    one, two = 0x3FF0000000000000, 0x4000000000000000
    cases = (
        ("fadd d0, d0, d0", Arm64Cpu, "0028601e", arm64_const.UC_ARM64_REG_D0,
         arm64_const.UC_ARM64_REG_D0, two),
        ("movaps xmm1, xmm0", X86Cpu, "0f28c8", x86_const.UC_X86_REG_XMM0,
         x86_const.UC_X86_REG_XMM1, one),
    )
    for text, cpu, code, source, result, want in cases:
        uc = cpu().uc
        code = bytes.fromhex(code)
        uc.mem_map(PAGE, PAGE)
        uc.mem_write(PAGE, code)
        uc.reg_write(source, one)
        uc.emu_start(PAGE, PAGE + len(code))
        if uc.reg_read(result) != want:
            raise RunnerError(f"{text} gives a wrong result")


def int_list(text):
    return [int(item, 0) for item in text.split(",")]


def parse_args():
    parser = argparse.ArgumentParser(prog="test-kos.sh")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("check", help="check the packages and the FP/SIMD units")
    insns = commands.add_parser("insns", help="list the mnemonics in a binary")
    insns.add_argument("binary")
    run = commands.add_parser("run", help="run a binary")
    run.add_argument("--mode", choices=("kos", "linux"), default="kos")
    run.add_argument("--dir", help="host directory the program may read and write")
    run.add_argument("--log", help="write one line per system call to this file")
    run.add_argument("--timeout", type=float, default=60, help="seconds (default 60)")
    run.add_argument("--fb", type=lambda s: int(s, 0), default=0, help="result of call 200")
    run.add_argument("--win", type=lambda s: int(s, 0), default=-1, help="result of call 210")
    run.add_argument("--poll", type=int_list, default=[0],
                     help="results of calls 203 and 212, in turn; the last one repeats")
    run.add_argument("--ticks", type=lambda s: int(s, 0), default=0, help="first tick count")
    run.add_argument("--tick-step", type=lambda s: int(s, 0), default=1,
                     help="ticks added by each YIELD; 0 stops the clock")
    run.add_argument("binary")
    run.add_argument("args", nargs=argparse.REMAINDER)
    return parser.parse_args()


def main():
    options = parse_args()
    if options.command == "check":
        check_fp()
        return 0
    with open(options.binary, "rb") as file:
        data = file.read()
    if options.command == "insns":
        print("\n".join(mnemonics(data)))
        return 0
    argv = [os.path.basename(options.binary), *options.args]
    return Machine(data, argv, options).run()


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RunnerError, OSError) as problem:
        print(f"emulator runner: {problem}", file=sys.stderr)
        sys.exit(EXIT_RUNNER_ERROR)
