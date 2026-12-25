"""Inclusive shares, to check sample.py's self times: gdb stops the running program now and then (a SIGINT from a
shell beside it) and reads the whole stack.

    N=300 taskset -c CPU gdb -q -batch -x stacks.py --args BINARY --machine FILE"""
import collections
import os
import subprocess

import gdb

N = int(os.environ.get("N", "300"))
for setting in ["pagination off", "debuginfod enabled off"]:
    gdb.execute("set " + setting)
gdb.execute("handle SIGINT stop print nopass")
gdb.execute("starti > /dev/null" if not gdb.parameter("args") else f"starti {gdb.parameter('args')} > /dev/null")
pid = gdb.selected_inferior().pid
poker = subprocess.Popen(["sh", "-c", f"sleep 0.3; while kill -INT {pid} 2>/dev/null; do sleep {os.environ.get('EVERY', '0.15')}; done"])
taken, cut, inclusive = 0, 0, collections.Counter()
while taken < N and gdb.selected_inferior().pid:
    gdb.execute("continue")
    for thread in gdb.selected_inferior().threads():
        thread.switch()
        names, frame = [], gdb.newest_frame()
        while frame is not None and len(names) < 60:
            names.append(frame.name() or "?")
            frame = frame.older()
        # The main thread only waits for the interpreter's. A stack that stops short of `move_one` can't be placed.
        if "std::thread::finish" not in names:
            taken += 1
            cut += not any("move_one" in n for n in names)
            inclusive.update(set(names))
poker.kill()
print(f"{taken} stacks of the interpreter's thread, {cut} of them without `move_one` (cut short, or outside a move)")
for name, n in inclusive.most_common(30):
    print(f"{100 * n / taken:5.1f}%  {name}")
if gdb.selected_inferior().pid:
    gdb.execute("kill")
