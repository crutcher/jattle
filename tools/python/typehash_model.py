"""The type-hash oracle (#1610; RFC 08's model, from `docs/frontier/reviews/08/typehash_model.py` on
#929's and #1499's branches): Julia 1.14.0-rc1's `objectid` and `hash` of types, struct instances and
modules, recomputed from the C runtime's recipe, and checked against `tools/julia/typehash_probe.jl`'s
output. `crates/verne/base/src/objectid.rt` ports the same recipe in Rattle; this model is what the
port's tests and the types crate's are checked against where no Julia runs.

    python3 -I tools/python/typehash_model.py tests/typehash/rc1-1.txt [run2.txt ...]
    tools/shell/julia_probe.sh tools/julia/typehash_probe.jl > run.txt     a new run

Input from each run: only its `build_id` lines (each module's `build_id`, read with
`Base.module_build_id`, whose low word is the field `m->build_id.lo` that `src/datatype.c:85` reads:
`jl_uuid_t` is `{hi, lo}`, `src/julia.h:979-982`, and `module_build_id` returns `hi << 64 | lo`,
`base/loading.jl:3274-3277`). Everything else is computed here and compared with the run's
`objectid`/`hash` lines. No Julia hash is called. A run-time module's build id (`A`'s) changes from
process to process, so its rows are Any (ADR 0008); the model still matches each run given its ids.

The recipe, all at tag v1.14.0-rc1:
  - symbol hash: `inthash(-(memhash(name) ^ 0xAAAA...))` (`src/symbol.c:22-27`); `memhash` is
    MurmurHash3_x64_128 with seed 0xcafe8881, second word (`src/support/hashing.c`);
  - type name: `bitmix(bitmix(module ? module->build_id.lo : 0, name->hash), 0xa1ada1da)`
    (`src/datatype.c:85`); `bitmix(a, b) = int64hash(a ^ bswap64(b))` (`src/support/hashing.h`).
    Every type name made by `jl_init_types` gets module NULL, so build id 0 (`src/jltypes.c:3440`,
    `core` is NULL there except at `:3909-3918`, where no type is made);
  - a datatype's `hash` field (32 bits): `typekey_hash` (`src/jltypes.c:2062-2085`): start at 3, mix
    in each parameter's `type_hash` (`:1977-2021`: a datatype's own `hash`; any other value's objectid,
    truncated), then `bitmix(~name->hash, h)`; zero becomes 1;
  - `objectid` of a datatype is its `hash` field (`src/builtins.c:582-588`); of an immutable instance,
    `immut_id_(dt, v, dt->hash)` (`:575`, `:493-545`): `~h` if it has no bytes, `bits_hash(bytes) ^ h`
    if its bytes hold no pointer or padding, else `bitmix(h, objectid(field))` field by field; of a
    `String`, `memhash_seed(bytes, 0xedc3b677)` (`:552-557`); of a module, `m->hash`
    (`:566-569`), set at creation to `bitmix(name->hash, parent ? parent->hash : Module's hash)`
    (`src/module.c:618-619`);
  - `hash(T::Type, h) = hash(jl_type_hash(T), h)` (`base/hashing.jl:45`) and
    `hash(x, h) = hash(objectid(x), h)` (`:46`), with `hash(::UInt64, h) =
    hash_finalizer(3h - x)` (`:52-62`, `:72`) and `HASH_SEED` (`:3`);
  - `Dict` order: slot `hash & (sz-1)`, linear probing, `sz = 16` below 11 entries
    (`base/dict.jl:128-132`, `base/abstractdict.jl:587`).
"""
import struct
import sys

M64 = (1 << 64) - 1
M32 = (1 << 32) - 1
HASH_SEED = 0xbdd89aa982704029


# ---- src/support/hashing.{h,c}

def int32hash(a):
    a &= M32
    a = (a + 0x7ed55d16 + (a << 12)) & M32
    a = (a ^ 0xc761c23c ^ (a >> 19)) & M32
    a = (a + 0x165667b1 + (a << 5)) & M32
    a = ((a + 0xd3a2646c) ^ (a << 9)) & M32
    a = (a + 0xfd7046c5 + (a << 3)) & M32
    a = (a ^ 0xb55a4f09 ^ (a >> 16)) & M32
    return a


def int64hash(k):
    k &= M64
    k = ((~k) + (k << 21)) & M64
    k ^= k >> 24
    k = (k + (k << 3) + (k << 8)) & M64
    k ^= k >> 14
    k = (k + (k << 2) + (k << 4)) & M64
    k ^= k >> 28
    k = (k + (k << 31)) & M64
    return k


def bswap64(x):
    return int.from_bytes((x & M64).to_bytes(8, "little"), "big")


def bitmix(a, b):
    return int64hash((a & M64) ^ bswap64(b & M64))


def _rotl(x, r):
    return ((x << r) | (x >> (64 - r))) & M64


def _fmix(k):
    k ^= k >> 33
    k = (k * 0xff51afd7ed558ccd) & M64
    k ^= k >> 33
    k = (k * 0xc4ceb9fe1a85ec53) & M64
    k ^= k >> 33
    return k


def murmur3_x64_128(data, seed):
    c1, c2 = 0x87c37b91114253d5, 0x4cf5ad432745937f
    h1 = h2 = seed & M32
    n = len(data)
    nblocks = n // 16
    for i in range(nblocks):
        k1, k2 = struct.unpack_from("<QQ", data, 16 * i)
        k1 = (k1 * c1) & M64; k1 = _rotl(k1, 31); k1 = (k1 * c2) & M64; h1 ^= k1
        h1 = _rotl(h1, 27); h1 = (h1 + h2) & M64; h1 = (h1 * 5 + 0x52dce729) & M64
        k2 = (k2 * c2) & M64; k2 = _rotl(k2, 33); k2 = (k2 * c1) & M64; h2 ^= k2
        h2 = _rotl(h2, 31); h2 = (h2 + h1) & M64; h2 = (h2 * 5 + 0x38495ab5) & M64
    tail = data[16 * nblocks:]
    k1 = k2 = 0
    for i in range(len(tail) - 1, 7, -1):
        k2 ^= tail[i] << (8 * (i - 8))
    if len(tail) > 8:
        k2 = (k2 * c2) & M64; k2 = _rotl(k2, 33); k2 = (k2 * c1) & M64; h2 ^= k2
    for i in range(min(len(tail), 8) - 1, -1, -1):
        k1 ^= tail[i] << (8 * i)
    if len(tail) > 0:
        k1 = (k1 * c1) & M64; k1 = _rotl(k1, 31); k1 = (k1 * c2) & M64; h1 ^= k1
    h1 ^= n; h2 ^= n
    h1 = (h1 + h2) & M64; h2 = (h2 + h1) & M64
    h1 = _fmix(h1); h2 = _fmix(h2)
    h1 = (h1 + h2) & M64; h2 = (h2 + h1) & M64
    return h1, h2


def memhash(data, seed=0xcafe8881):
    return murmur3_x64_128(data, seed)[1]


def symhash(name):
    oid = memhash(name.encode()) ^ 0xAAAAAAAAAAAAAAAA
    return int64hash((-oid) & M64)


# ---- base/hashing.jl

def hash_finalizer(x):
    x ^= x >> 32
    x = (x * 0x63652a4cd374b267) & M64
    x ^= x >> 33
    return x


def jhash_uint64(x, h=HASH_SEED):
    return hash_finalizer((3 * h - x) & M64)


# ---- the type store: what a declaration must keep

class Ty:
    """A declared datatype: its name, the module whose build id its type name mixed in (`"C"` for one
    made by `jl_init_types`, so build id 0), and its parameters."""
    def __init__(self, name, module, params=()):
        self.name, self.module, self.params = name, module, tuple(params)


class Val:
    """A non-type parameter or an instance: its type and how `immut_id_` sees its bytes."""
    def __init__(self, ty, kind, data=None, fields=()):
        self.ty, self.kind, self.data, self.fields = ty, kind, data, tuple(fields)


class Sym:
    def __init__(self, name):
        self.name = name


class Mod:
    def __init__(self, name, parent=None):
        self.name, self.parent = name, parent


class Model:
    """`recipe` 1.14 seeds a type name with its module's `build_id.lo` (rc1, `src/datatype.c:85`);
    1.15 with its module's `hash` (the nightly, from commit 8dda794eec, #65077)."""
    def __init__(self, build_ids, recipe="1.14"):
        self.recipe = recipe
        self.lo = {k: v[1] for k, v in build_ids.items()}
        self.lo["C"] = 0

    def seed(self, module):
        if module == "C":
            return 0
        if self.recipe == "1.14":
            return self.lo[module]
        return self.objectid(MODULE_OF[module])

    def tnhash(self, t):
        return bitmix(bitmix(self.seed(t.module), symhash(t.name)), 0xa1ada1da)

    def type_hash(self, p):
        if isinstance(p, Ty):
            return self.dt_hash(p)
        h = self.objectid(p) & M32
        return h or 1

    def dt_hash(self, t):
        h = 3
        for p in t.params:
            h = bitmix(self.type_hash(p), h) & M32
        h = bitmix(~self.tnhash(t) & M64, h) & M32
        return h or 1

    def objectid(self, v):
        if isinstance(v, Ty):
            return self.dt_hash(v)
        if isinstance(v, Sym):
            return symhash(v.name)
        if isinstance(v, Mod):
            parent = self.objectid(v.parent) if v.parent else self.dt_hash(MODULE)
            return bitmix(symhash(v.name), parent)
        h = self.dt_hash(v.ty)
        if v.kind == "string":
            return memhash(v.data, 0xedc3b677)
        if v.kind == "empty":
            return ~h & M64
        if v.kind == "bits":
            b = v.data
            if len(b) == 1:
                hb = int32hash(b[0] if b[0] < 128 else b[0] - 256)
            elif len(b) == 8:
                hb = int64hash(int.from_bytes(b, "little"))
            else:
                hb = memhash(b)
            return hb ^ h
        if v.kind == "fields":
            for f in v.fields:
                h = bitmix(h, self.objectid(f))
            return h
        raise ValueError(v.kind)

    def hash(self, v):
        if isinstance(v, Ty):                                  # hashing.jl:45, through jl_type_hash
            return jhash_uint64(self.dt_hash(v))
        if isinstance(v, Sym):                                 # hash(::Symbol) is its objectid
            return self.objectid(v)
        if isinstance(v, Val) and v.kind == "string":          # strings hash by content, not modelled
            return None
        return jhash_uint64(self.objectid(v))                  # hashing.jl:46

    def dict_order(self, keys):
        sz, slots = 16, [None] * 16
        for k in keys:
            i = self.hash(k) & (sz - 1)
            while slots[i] is not None:
                i = (i + 1) & (sz - 1)
            slots[i] = k
        return [k for k in slots if k is not None]


def i64(x):
    return struct.pack("<q", x)


def f64(x):
    return struct.pack("<d", x)


# Core, made by jl_init_types (src/jltypes.c), so type-name build id 0:
ANY, INT64, BOOL, UINT8, STRING, SYMBOL, NOTHING, MODULE, DATATYPE = (
    Ty(n, "C") for n in ("Any", "Int64", "Bool", "UInt8", "String", "Symbol", "Nothing", "Module", "DataType"))
# Core, declared in base/boot.jl:265-284 after Core exists:
FLOAT64, CHAR, INT8, INT128 = (Ty(n, "Core") for n in ("Float64", "Char", "Int8", "Int128"))

CORE_MOD = Mod("Core")
CPU = Val(Ty("AddrSpace", "C", [CORE_MOD]), "bits", b"\x00")      # Core.CPU, src/jltypes.c:3828
MEMORY_UINT8 = Ty("GenericMemory", "C", [Sym("not_atomic"), UINT8, CPU])

ONE = Val(INT64, "bits", i64(1))
MAIN_P, MAIN_S, MAIN_R, MAIN_W = (Ty(n, "Main") for n in ("P", "S", "R", "W"))
MAIN_PP_INT = Ty("PP", "Main", [INT64])
A_P, A_Q = Ty("P", "A"), Ty("Q", "A")

TYPES = {
    "Any": ANY, "Int64": INT64, "Bool": BOOL, "UInt8": UINT8, "String": STRING, "Symbol": SYMBOL,
    "Nothing": NOTHING, "Module": MODULE, "DataType": DATATYPE,
    "Float64": FLOAT64, "Char": CHAR, "Int8": INT8, "Int128": INT128,
    "Vector{Int64}": Ty("Array", "C", [INT64, ONE]),
    "Tuple{Int64,Int64}": Ty("Tuple", "C", [INT64, INT64]),
    "Tuple{}": Ty("Tuple", "C"),
    "Memory{UInt8}": MEMORY_UINT8,
    "Dict{Int64,Int64}": Ty("Dict", "Base", [INT64, INT64]),
    "Base.RefValue{Int64}": Ty("RefValue", "Base", [INT64]),
    "IOBuffer": Ty("GenericIOBuffer", "Base", [MEMORY_UINT8]),
    "Base.OneTo{Int64}": Ty("OneTo", "Base", [INT64]),
    "Base.Order.ForwardOrdering": Ty("ForwardOrdering", "Base.Order"),
    "Main.P": MAIN_P, "Main.S": MAIN_S, "Main.R": MAIN_R, "Main.W": MAIN_W, "Main.PP{Int64}": MAIN_PP_INT,
    "A.P": A_P, "A.Q": A_Q,
}
INSTANCES = {
    "Main.P(1)": Val(MAIN_P, "bits", i64(1)),
    "Main.P(-7)": Val(MAIN_P, "bits", i64(-7)),
    "Main.S()": Val(MAIN_S, "empty"),
    "Main.R(1,2.5)": Val(MAIN_R, "bits", i64(1) + f64(2.5)),
    'Main.W("abc")': Val(MAIN_W, "fields", fields=[Val(STRING, "string", b"abc")]),
    "Main.PP{Int64}(3)": Val(MAIN_PP_INT, "bits", i64(3)),
    "A.P(1)": Val(A_P, "bits", i64(1)),
    "A.Q()": Val(A_Q, "empty"),
    "Symbol(:abc)": Sym("abc"),
    'String("abc")': Val(STRING, "string", b"abc"),
}
MAIN_MOD = Mod("Main")
BASE_MOD = Mod("Base", MAIN_MOD)
MODULES = {"Core": CORE_MOD, "Base": BASE_MOD, "Main": MAIN_MOD, "A": Mod("A", MAIN_MOD)}
MODULE_OF = dict(MODULES, **{"Base.Order": Mod("Order", BASE_MOD)})
DICTS = {
    "types": ([INT64, STRING, BOOL, FLOAT64], ["Int64", "String", "Bool", "Float64"]),
    "mixed": ([MAIN_S, A_Q, MAIN_P, INT64, A_P], ["S", "Main.A.Q", "P", "Int64", "Main.A.P"]),
    "Main.P": ([Val(MAIN_P, "bits", i64(i)) for i in range(1, 7)], [str(i) for i in range(1, 7)]),
    "A.P": ([Val(A_P, "bits", i64(i)) for i in range(1, 7)], [str(i) for i in range(1, 7)]),
}


def check(path):
    build_ids, rows, dicts, recipe = {}, [], {}, "1.14"
    for line in open(path):
        w = line.split()
        if w[0] == "version":
            recipe = "1.14" if w[1].startswith("1.14") else "1.15"
        elif w[0] == "build_id":
            build_ids[w[1]] = (int(w[2], 16), int(w[3], 16))
        elif w[0] in ("type", "inst", "module"):
            rows.append((w[0], w[1], int(w[2].split("=")[1]), int(w[3].split("=")[1])))
        elif w[0] == "dict":
            label = w[1]
            rest = line.split(None, 2)[2].strip()
            items = rest[rest.index("[") + 1:rest.rindex("]")]
            dicts[label] = [s.strip() for s in items.split(",")]
    m = Model(build_ids, recipe)
    ok = bad = 0
    fails = []
    for kind, label, oid, h in rows:
        v = {"type": TYPES, "inst": INSTANCES, "module": MODULES}[kind][label]
        got_oid, got_h = m.objectid(v), m.hash(v)
        for what, want, got in (("objectid", oid, got_oid), ("hash", h, got_h)):
            if got is None:
                continue
            if got == want:
                ok += 1
            else:
                bad += 1
                fails.append(f"  {kind} {label} {what}: rc1 {want} model {got}")
    for label, (keys, names) in DICTS.items():
        order = [names[keys.index(k)] for k in m.dict_order(keys)]
        if order == dicts[label]:
            ok += 1
        else:
            bad += 1
            fails.append(f"  dict {label}: rc1 {dicts[label]} model {order}")
    print(f"{path}: recipe {recipe}: {ok} of {ok + bad} values match (A's build id lo {build_ids['A'][1]:#018x})")
    for f in fails:
        print(f)
    return bad


def check_rfc09(path):
    """RFC 09's review ran `reviews/09/probes/typehash.jl` (`review/rfc-09` `f6b81e5`) on two builds:
    rc1 and a local 1.14 build with other build ids. Check each block's `hash` lines and type-keyed
    `Dict` order with that block's own three ids."""
    blocks = [b for b in open(path).read().split("\n\n") if b.strip()]
    bad = 0
    for b in blocks:
        lines = b.strip().split("\n")
        w = lines[1].split()
        ids = {w[1]: (0, int(w[2], 16)), w[3]: (0, int(w[4], 16)), w[5]: (0, int(w[6], 16))}
        m = Model(ids, "1.15" if "(master)" in lines[0] else "1.14")
        ok = n = 0
        for line in lines[2:]:
            if " hash " in line:
                label, h = line.split(" hash ")
                label = label.strip().replace("Int64, Int64", "Int64,Int64")
                n += 1
                if m.hash(TYPES[label]) == int(h):
                    ok += 1
                else:
                    print(f"  {lines[0]} {label}: rc1 {h} model {m.hash(TYPES[label])}")
            elif line.startswith("Dict{DataType"):
                rc = [s.split(" => ")[0].strip() for s in line[line.index("(") + 1:line.rindex(")")].split(",")]
                keys = [INT64, STRING, BOOL, FLOAT64]
                names = ["Int64", "String", "Bool", "Float64"]
                order = [names[keys.index(k)] for k in m.dict_order(keys)]
                n += 1
                ok += order == rc
                if order != rc:
                    print(f"  {lines[0]} Dict order: rc1 {rc} model {order}")
        print(f"{path} [{lines[0]}]: recipe {m.recipe}: {ok} of {n} values match")
        bad += n - ok
    return bad


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--rfc09":
        sys.exit(1 if sum(check_rfc09(p) for p in args[1:]) else 0)
    sys.exit(1 if sum(check(p) for p in args) else 0)
