#!/usr/bin/env python3
"""Check one crate's specs, lemmas and proofs as they lie in the working tree, in seconds, without a Bazel build.

  check.py CRATE contracts                    specs and lemmas
  check.py CRATE theorem --only FUNCTION      proofs too; only this function's goals, and every proof file is still read

CRATE is a crate of crates/verne, such as eval, lower or cli. Once before, and again when a crate below has changed on disk:

  bazel build //crates/verne/eval:eval.dev //crates/verne/lower:lower.dev //crates/verne/cli:cli.dev

It runs Rattle with the very inputs that Bazel would give it, read from those `.dev` files. What it made for one crate is used for the crates above, so
check them in order: after `eval contracts`, `lower contracts` before `cli`. FUNCTION has to be the name of a function of the crate; a lemma's name gives
an error at once. It is a trial and no verdict: that is `bazel build //crates/verne/CRATE`.

Environment: THREADS (default 6), OUT (where it writes; default a folder of this checkout's own under the system's temporary folder), LINES (default 60).
"""
import glob, hashlib, os, re, shlex, subprocess, sys, tempfile, time

if len(sys.argv) < 3 or sys.argv[2] not in ('contracts', 'theorem'):
    sys.exit(__doc__)
crate, step, options = sys.argv[1], sys.argv[2], sys.argv[3:]
here = os.path.dirname(os.path.abspath(__file__))
root = subprocess.run(['git', '-C', here, 'rev-parse', '--show-toplevel'], capture_output=True, text=True, check=True).stdout.strip()
out = os.environ.get('OUT') or os.path.join(tempfile.gettempdir(), 'verne-check-' + hashlib.sha256(root.encode()).hexdigest()[:12])
os.makedirs(out, exist_ok=True)

dev = f'{root}/bazel-bin/crates/verne/{crate}/{crate}.dev'
if not os.path.exists(dev):
    sys.exit(f'{dev} is missing. First: bazel build //crates/verne/{crate}:{crate}.dev')
files = os.path.realpath(dev + '.runfiles')
command = next(line for line in open(dev).read().split('\n') if ' theorem ' in line)

# The options with a value that Bazel gives, in their order.
VALUED = ('--logic', '--contracts', '--interface', '--records', '--logic-hashes', '--checked-logic')
words, given, i = shlex.split(command), [], 0
while i < len(words):
    if words[i] in VALUED:
        given.append((words[i], words[i + 1]))
        i += 1
    i += 1


def place(p):
    """Where an input lies: ours, if an earlier check made it, or Bazel's."""
    if p.startswith('crates/'):
        ours = f'{out}/{os.path.basename(p)}'
        if os.path.exists(ours) and p.endswith(('.contracts', '.records')):
            return ours
        bazels = f'{files}/_main/{p}'
        return bazels if os.path.exists(bazels) else f'{root}/bazel-bin/{p}'
    if '=' in p:
        name, path = p.split('=', 1)
        return name + '=' + os.path.normpath(f'{files}/_main/{path}')
    return os.path.normpath(f'{files}/_main/{p}')


theorem = step == 'theorem'
run = ['nice', '-n', '19', f'{files}/rattle+/rattle', step, '--threads', os.environ.get('THREADS', '6'), *options, '--untracked', '--crate-name', crate]
run += ['--trial', '--output', f'{out}/{crate}.theorem'] if theorem else ['--output', f'{out}/{crate}.contracts']
for option, value in given:
    if theorem or option != '--records':
        run += [option, place(value)]


def texts(folder, option, prefix=''):
    base = f'{root}/crates/verne/{crate}/{folder}'
    for f in sorted(glob.glob(f'{base}/**/*.antt', recursive=True)):
        run.extend([option, f'{prefix}{os.path.relpath(f, base)}={f}'])


spec = '--spec' if theorem else '--antt'
texts('lemmas', spec, 'Lemmas/')
texts('specs', spec)
if theorem:
    texts('proofs', '--antt')
run.append(f'{root}/crates/verne/{crate}/src/lib.rt')

start = time.time()
done = subprocess.run(run, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=root)
text = re.sub(r'\x1b\[[0-9;]*m', '', done.stdout)
log = f'{out}/{crate}.{step}.log'
with open(log, 'w') as f:
    f.write(text)
lines = [line for line in text.split('\n') if 'brought in here' not in line and 'nothing in this file uses' not in line]
print('\n'.join(lines[:int(os.environ.get('LINES', '60'))]))
print(f'[{crate} {step}: exit {done.returncode}, {time.time() - start:.1f} s; all of it in {log}]')
sys.exit(done.returncode)
