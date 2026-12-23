# Generates load-shaped programs for RFC 07's second spike: files shaped like slice A of upstream Base
# (boot.jl plus the Base_compiler.jl closure: about 3,000 top-level statements and about 6,000 methods,
# with skewed method tables, Core.kwcall 1,206 methods, iterate 288, show 258), written in the part of
# Julia that the verne binary of 2026-12-23 runs: no strings, no `const`, no keyword methods, no field
# access. Each program comes in three variants, so that time can be split by subtraction:
#   NAME.full.jl   every statement runs;
#   NAME.lower.jl  each definition wrapped in `if false ... end`: parsed and lowered, never defined;
#   NAME.parse.jl  an undefined name first: the whole file is parsed (and converted to `Expr`), then the
#                  first statement throws `UndefVarError`. (A stray `)` first was slower than the
#                  lowered variant: the CLI's syntax-error path costs more than the parse, #315.)
#   NAME.nocall.jl the full program without its 20 calls at the end (added by RFC 10's review: the calls
#                  are dispatch, not defining, and cost half of a3k's time on the shipped binary).
# Copied from RFC 07's review (branch review/rfc-07, docs/frontier/reviews/07/slice_a.py) for RFC 10's
# stage-1 spike; RFC 10's review added the nocall variant and a_quad (four times a3k).
# Usage: python3 -I slice_a.py OUTDIR
import itertools, os, random, sys

out = sys.argv[1] if len(sys.argv) > 1 else '.'
rng = random.Random(7)

N_ABSTRACT, N_STRUCT = 25, 50          # 75 types, Base.jl's 205 scaled to slice A
N_GLOBALS = 150                         # Base's 422 `const`, scaled; plain globals here
N_CALLS = 20                            # bare top-level calls
BIG = [('kwcall_', 1206), ('iterate_', 288), ('show_', 258)]


def types():
    ts = ['Int64', 'Float64', 'Bool', 'Nothing', 'Any', 'Union{Int64,Bool}', 'Tuple{Int64,Int64}',
          'Tuple{}', 'Union{Nothing,Float64}']
    ts += ['A%d' % i for i in range(N_ABSTRACT)] + ['S%d' % i for i in range(N_STRUCT)]
    return ts


T = types()


def sigs(k):
    """k distinct signatures: arity 1 first, then 2, 3, 4, each a product over T."""
    got = []
    for arity in range(1, 5):
        for s in itertools.product(T, repeat=arity):
            got.append(s)
            if len(got) == k:
                return got
    return got


def body(names, i):
    """A small body of the kinds Base has: a local or two, an `if`, a `while`, a call."""
    a = names[0]
    shape = i % 4
    if shape == 0:
        return None                                        # short form, `f(x) = 1`
    if shape == 1:
        return ['t = %d' % i, 'if t > 3', '    t = t - 1', 'end', 't']
    if shape == 2:
        return ['s = 0', 'j = 0', 'while j < 3', '    j = j + 1', '    s = s + j', 'end', 's']
    return ['u = (1, 2)', 'v = %d' % (i % 7), 'w = v + 1', 'w']


def method(fname, sig, i, defaults=0):
    names = ['a%d' % j for j in range(len(sig))]
    params = ', '.join('%s::%s' % (n, t) for n, t in zip(names, sig))
    params += ''.join(', d%d = %d' % (j, j) for j in range(defaults))
    b = body(names, i)
    if b is None:
        return ['%s(%s) = %d' % (fname, params, i % 10)]
    return ['function %s(%s)' % (fname, params)] + ['    ' + l for l in b] + ['end']


def zipf_sizes(total, n, s=1.1):
    w = [1 / (k ** s) for k in range(1, n + 1)]
    c = total / sum(w)
    sizes = [max(1, round(c * x)) for x in w]
    return sizes


def program(n_methods, n_tail_fns, default_share):
    """Statements as lists of lines, and how many methods they define."""
    stmts, methods = [], 0
    for i in range(N_ABSTRACT):
        stmts.append(('def', ['abstract type A%d end' % i]))
    for i in range(N_STRUCT):
        stmts.append(('def', ['struct S%d <: A%d' % (i, i % N_ABSTRACT), '    f::Int64', 'end']))
        methods += 1                                       # its constructor
    for i in range(N_GLOBALS):
        stmts.append(('run', ['g%d = %d' % (i, i)]))
    tables = list(BIG)
    rest = n_methods - sum(k for _, k in BIG) - N_STRUCT
    for j, k in enumerate(zipf_sizes(rest, n_tail_fns)):
        tables.append(('f%d_' % j, k))
    defs, i = [], 0
    for fname, k in tables:
        left = k
        for sig in sigs(k * 2):
            if left <= 0:
                break
            # A definition with defaults defines one more method per default: only where the longer
            # signatures it adds can't be another statement's (the extra parameters are untyped).
            d = 1 if (len(sig) == 1 and k <= len(T) and left >= 2 and rng.random() < default_share) else 0
            defs.append(('def', method(fname, sig, i, d)))
            left -= 1 + d
            methods += 1 + d
            i += 1
    rng.shuffle(defs)
    stmts += defs
    for i in range(N_CALLS):
        stmts.append(('run', ['println(f%d_(%d))' % (i, i)]))
    return stmts, methods


def write(name, stmts):
    lines = [l for _, s in stmts for l in s]
    with open(os.path.join(out, name + '.full.jl'), 'w') as f:
        f.write('\n'.join(lines) + '\n')
    with open(os.path.join(out, name + '.parse.jl'), 'w') as f:
        f.write('undefined_name_first\n' + '\n'.join(lines) + '\n')
    wrapped = []
    for kind, s in stmts:
        if kind == 'def' and not s[0].startswith(('abstract', 'struct')):
            wrapped += ['if false'] + s + ['end']
        elif kind == 'run' and s[0].startswith('println'):
            wrapped += ['println(0)']                    # its callee isn't defined here
        else:
            wrapped += s
    with open(os.path.join(out, name + '.lower.jl'), 'w') as f:
        f.write('\n'.join(wrapped) + '\n')
    with open(os.path.join(out, name + '.nocall.jl'), 'w') as f:
        f.write('\n'.join(l for l in lines if not l.startswith('println(f')) + '\n')


if __name__ == '__main__':
    os.makedirs(out, exist_ok=True)
    # slice A: about 3,000 statements and 6,000 methods; then a half and a double, to see the growth.
    for name, nm, nf, ds in (('a3k', 6000, 1500, 0.0), ('a_half', 3000, 750, 0.0), ('a_dbl', 12000, 3000, 0.0),
                             ('a_dflt', 6000, 1500, 0.9), ('a_quad', 24000, 6000, 0.0)):
        if name == 'a_quad':
            rng.seed(7)                                  # as RFC 10's review generated it, on its own
        stmts, methods = program(nm, nf, ds)
        write(name, stmts)
        print('%-7s statements %5d  methods %5d  lines %6d' % (name, len(stmts), methods,
                                                               sum(len(s) for _, s in stmts)))
