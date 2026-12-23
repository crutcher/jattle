"""Times the verne binary on each file: N runs (default 3), CPU (user+sys) and wall seconds, medians.
Usage: python3 -I run.py [-n N] FILE..."""
import os, resource, subprocess, sys, time, statistics
B = os.environ.get("VERNE", "bazel-bin/crates/verne/cli/verne/verne")
args = sys.argv[1:]
n = 3
if args[:1] == ['-n']:
    n = int(args[1]); args = args[2:]
for f in args:
    cpus, walls, out = [], [], b''
    for _ in range(n):
        r0 = resource.getrusage(resource.RUSAGE_CHILDREN)
        t0 = time.monotonic()
        p = subprocess.run(['nice', '-n', '19', 'taskset', '-c', '16-31', B, f], capture_output=True)
        walls.append(time.monotonic() - t0)
        r1 = resource.getrusage(resource.RUSAGE_CHILDREN)
        cpus.append((r1.ru_utime - r0.ru_utime) + (r1.ru_stime - r0.ru_stime))
        out = (p.stdout + p.stderr)
    first = out.decode(errors='replace').splitlines()[:1]
    print(f'{os.path.basename(f):24s} cpu {statistics.median(cpus):7.2f}  wall {statistics.median(walls):7.2f}  '
          f'out: {first[0][:70] if first else ""}', flush=True)
