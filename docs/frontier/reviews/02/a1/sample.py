#!/usr/bin/env python3
"""Self time by symbol, where `perf` is refused (`perf_event_paranoid` 4): the script starts the program, traces it
(ptrace, its own child, no privilege), and every few milliseconds stops the busiest thread, reads its instruction
pointer and lets it go on. A share of samples is a share of running time.

    python3 docs/frontier/reviews/02/a1/sample.py CPU BINARY [ARG...]"""
import collections
import bisect
import ctypes
import os
import subprocess
import sys
import time

libc = ctypes.CDLL(None, use_errno=True)
libc.ptrace.restype = ctypes.c_long
libc.ptrace.argtypes = [ctypes.c_long, ctypes.c_long, ctypes.c_void_p, ctypes.c_void_p]
CONT, GETREGS, SEIZE, INTERRUPT = 7, 12, 0x4206, 0x4207
TRACECLONE, TRACEEXEC, EXITKILL = 0x8, 0x10, 0x100000
EVENT_STOP = 128
WALL = 0x40000000
PERIOD = 0.002


class Regs(ctypes.Structure):
    _fields_ = [(n, ctypes.c_ulonglong) for n in
                "r15 r14 r13 r12 rbp rbx r11 r10 r9 r8 rax rcx rdx rsi rdi orig_rax rip cs eflags rsp ss fs_base gs_base ds es fs gs".split()]


def ptrace(request, pid, data=0):
    return libc.ptrace(request, pid, None, data)


def running(pid, tid):
    try:
        with open(f"/proc/{pid}/task/{tid}/stat", "rb") as f:
            return f.read().rsplit(b")", 1)[1].split()[0] == b"R"
    except OSError:
        return False


def symbols(binary):
    """The text symbols, by address."""
    out = subprocess.run(["nm", "-n", "-C", "--defined-only", binary], capture_output=True, text=True, check=True).stdout
    table = [(int(a, 16), name) for a, kind, name in (l.split(" ", 2) for l in out.splitlines()) if kind in "tTwW"]
    return [a for a, _ in table], [n for _, n in table]


def main(cpu, binary, *args):
    binary = os.path.realpath(binary)
    os.sched_setaffinity(0, {int(cpu)})
    pid = os.fork()
    if pid == 0:
        os.kill(os.getpid(), 19)
        null = os.open("/dev/null", os.O_WRONLY)
        os.dup2(null, 1)
        os.execv(binary, [binary, *args])
    os.waitpid(pid, os.WUNTRACED)
    assert ptrace(SEIZE, pid, TRACECLONE | TRACEEXEC | EXITKILL) == 0, os.strerror(ctypes.get_errno())
    os.kill(pid, 18)
    threads, samples, base, regs = {pid}, [], None, Regs()

    def settle(tid, status):
        """A stop that isn't ours: note a new thread, pass a signal on, and let it go on."""
        if os.WIFEXITED(status) or os.WIFSIGNALED(status):
            threads.discard(tid)
            return
        threads.add(tid)
        signal, event = os.WSTOPSIG(status), status >> 16
        ptrace(CONT, tid, signal if event == 0 and signal not in (5, 19) else 0)

    started = time.perf_counter()
    while threads:
        while True:
            try:
                tid, status = os.waitpid(-1, os.WNOHANG | WALL)
            except ChildProcessError:
                threads.clear()
                break
            if tid == 0:
                break
            settle(tid, status)
        time.sleep(PERIOD)
        for tid in list(threads):
            if not running(pid, tid) or ptrace(INTERRUPT, tid) != 0:
                continue
            while True:
                got, status = os.waitpid(tid, WALL)
                if os.WIFSTOPPED(status) and status >> 16 == EVENT_STOP:
                    break
                settle(got, status)
                if tid not in threads:
                    break
            if tid not in threads:
                continue
            if base is None:
                with open(f"/proc/{pid}/maps") as f:
                    base = min(int(l.split("-")[0], 16) for l in f if l.rstrip().endswith(binary))
            assert libc.ptrace(GETREGS, tid, None, ctypes.byref(regs)) == 0
            samples.append(regs.rip - base)
            ptrace(CONT, tid)

    addresses, names = symbols(binary)
    counts = collections.Counter()
    for a in samples:
        i = bisect.bisect_right(addresses, a) - 1
        counts[names[i] if 0 <= i and a < 1 << 30 else "(outside the binary)"] += 1
    total = len(samples)
    print(f"{total} samples, {time.perf_counter() - started:.1f} s, every {PERIOD * 1000:.0f} ms")
    print("| Self % | Samples | Symbol |")
    print("|---|---|---|")
    for name, n in counts.most_common(20):
        print(f"| {100 * n / total:.1f} | {n} | `{name}` |")
    print(f"the other {len(counts) - 20 if len(counts) > 20 else 0} symbols: {100 * sum(n for _, n in counts.most_common()[20:]) / total:.1f}%")
    with open(os.environ.get("SAMPLES", os.devnull), "w") as f:
        for name, n in counts.most_common():
            f.write(f"{n}\t{name}\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
