//! An engine that runs a loop over blocks of up to 512 lanes. A program is data: numbers, bits and columns, and
//! instructions on them. It has no instruction for a particular loop.
#![feature(portable_simd)]
#![allow(clippy::missing_safety_doc, clippy::needless_range_loop)]
mod ops;
use ops::{B, F, L, W};

#[repr(C)]
#[derive(Copy, Clone)]
pub struct Arr { p: *mut u8, len: usize }

pub struct Machine {
    code: Vec<[u32; 8]>, t: Vec<F>, r: Vec<*mut u64>, own: Vec<*mut u64>, arr: Vec<Arr>, _cells: Vec<u64>, saved: Vec<(usize, *mut u64)>,
    /// The lanes: how many, which are live (0: all), and their numbers in the block and in the region around (null: their own).
    n: usize, live: usize, bids: *const u64, cids: *const u64, inner: bool, leaving: [u64; W], gone: Vec<(u32, u32)>,
    /// The first event of the block in Julia's order: its lane, its place in the turn, what it is.
    ev: bool, ev_lane: usize, ev_seq: u32, ev_fail: bool, ev_k: u32, lane: usize,
    /// Old contents of what a block has stored before its end.
    /// A branch: the lanes that take it, and whether they were moved to the front.
    amask: [u64; W], apacked: bool, aall: bool,
    log: Vec<(*mut u8, u64, u32)>, logging: bool, clash: bool, ranges: Vec<Range>, site: u32, fr: Frames, halt: bool, ns: usize, nc: usize, wide: usize,
}
/// All places `base + step * lane` that a block has touched of one array: how far apart the bases lie.
#[derive(Copy, Clone, Default)]
struct Range { any: bool, stores: bool, first: i64, lo: i64, hi: i64, gcd: u64, step: i64, mixed: bool }

/// Frames of a recursion: one for each depth. A frame holds up to 512 calls, in columns of its own. `regs` are the columns (and sets of
/// bits) that the function's body uses; `root` says which lane of the loop a call belongs to.
#[derive(Default)]
struct Frames { regs: Vec<(usize, bool)>, place: Vec<usize>, cells: Vec<Vec<u64>>, root: Vec<Vec<u64>>, depth: usize, body: (usize, usize), on: bool, calls: u64, fail: Option<(usize, u32, u32)>, mixed: bool, over: bool }
const DEEPEST: usize = 400; const MOST: u64 = 1 << 32;

const GO: u32 = 0; const LEFT: u32 = 1; const STOP: u32 = 2;

macro_rules! ops { ($($name:ident)*) => { #[allow(non_camel_case_types, clippy::upper_case_acronyms)] #[derive(Copy, Clone, PartialEq)] #[repr(u32)] enum C { $($name),* } const NAMES: &[&str] = &[$(stringify!($name)),*]; }; }
ops! {
    NOP ULOOP UIF LEAVES FAILS BLOCK CAPN CAPU EVB EVA VLOOP LVB CAPV CAPS CAPB CAPK PK PKB LASTV LASTB LASTA ADVA SWAP CLRB IDX ARM SCAT SHFT REC RLST PARG CALLS CALL PASS RESV PRET RL HALT
    SER LNA LDL LDB STL STB SEV LDC LDG LDS STC STG STS SSTS OUT FLUSH OWN BAND BOR BXOR BNOT BANDN BFILL CMPA FOLD GFOLD VFOLD
    mov add sub mul and or xor shl lshr ashr sdiv udiv srem urem ctpop ctlz cttz bswap bitrev eq ne slt sle ult ule not select
    fadd fsub fmul fdiv fneg fabs fsqrt ffloor fceil ftrunc frint fma fmin fmax fcopysign feq fne flt fle
    hadd hsub hmul hdiv hneg habs hsqrt hfloor hceil htrunc hrint hma hmin hmax hcopysign heq hne hlt hle
    sitofp uitofp sitofh uitofh fptosi fptoui hptosi hptoui fpext fptrunc sadd_o ssub_o smul_o uadd_o usub_o umul_o
}

#[inline(always)] fn sf(x: u64) -> f64 { f64::from_bits(x) }
#[inline(always)] fn sh(x: u64) -> f32 { f32::from_bits(x as u32) }
#[inline(always)] fn uh(x: f32) -> u64 { x.to_bits() as u64 }

/// One operation on numbers.
#[inline(always)]
unsafe fn scalar(op: u32, x: u64, y: u64, z: u64) -> u64 {
    let op: C = unsafe { std::mem::transmute(op) };
    match op {
        C::mov => x, C::add => x.wrapping_add(y), C::sub => x.wrapping_sub(y), C::mul => x.wrapping_mul(y), C::and => x & y, C::or => x | y, C::xor => x ^ y,
        C::shl => if y < 64 { x << y } else { 0 }, C::lshr => if y < 64 { x >> y } else { 0 }, C::ashr => ((x as i64) >> y.min(63)) as u64,
        C::sdiv => if y == 0 { 0 } else { (x as i64).wrapping_div(y as i64) as u64 }, C::udiv => if y == 0 { 0 } else { x / y },
        C::srem => if y == 0 { 0 } else { (x as i64).wrapping_rem(y as i64) as u64 }, C::urem => if y == 0 { 0 } else { x % y },
        C::ctpop => x.count_ones() as u64, C::ctlz => x.leading_zeros() as u64, C::cttz => x.trailing_zeros() as u64, C::bswap => x.swap_bytes(), C::bitrev => x.reverse_bits(),
        C::eq => (x == y) as u64, C::ne => (x != y) as u64, C::slt => ((x as i64) < y as i64) as u64, C::sle => ((x as i64) <= y as i64) as u64, C::ult => (x < y) as u64, C::ule => (x <= y) as u64,
        C::not => x ^ 1, C::select => if x != 0 { y } else { z },
        C::fadd => (sf(x) + sf(y)).to_bits(), C::fsub => (sf(x) - sf(y)).to_bits(), C::fmul => (sf(x) * sf(y)).to_bits(), C::fdiv => (sf(x) / sf(y)).to_bits(),
        C::fneg => (-sf(x)).to_bits(), C::fabs => sf(x).abs().to_bits(), C::fsqrt => sf(x).sqrt().to_bits(), C::ffloor => sf(x).floor().to_bits(), C::fceil => sf(x).ceil().to_bits(),
        C::ftrunc => sf(x).trunc().to_bits(), C::frint => sf(x).round_ties_even().to_bits(), C::fma => sf(x).mul_add(sf(y), sf(z)).to_bits(),
        C::fmin => ops::fmin1(sf(x), sf(y)).to_bits(), C::fmax => ops::fmax1(sf(x), sf(y)).to_bits(), C::fcopysign => sf(x).copysign(sf(y)).to_bits(),
        C::feq => (sf(x) == sf(y)) as u64, C::fne => (sf(x) != sf(y)) as u64, C::flt => (sf(x) < sf(y)) as u64, C::fle => (sf(x) <= sf(y)) as u64,
        C::hadd => uh(sh(x) + sh(y)), C::hsub => uh(sh(x) - sh(y)), C::hmul => uh(sh(x) * sh(y)), C::hdiv => uh(sh(x) / sh(y)),
        C::hneg => uh(-sh(x)), C::habs => uh(sh(x).abs()), C::hsqrt => uh(sh(x).sqrt()), C::hfloor => uh(sh(x).floor()), C::hceil => uh(sh(x).ceil()),
        C::htrunc => uh(sh(x).trunc()), C::hrint => uh(sh(x).round_ties_even()), C::hma => uh(sh(x).mul_add(sh(y), sh(z))),
        C::hmin => uh(ops::hmin1(sh(x), sh(y))), C::hmax => uh(ops::hmax1(sh(x), sh(y))), C::hcopysign => uh(sh(x).copysign(sh(y))),
        C::heq => (sh(x) == sh(y)) as u64, C::hne => (sh(x) != sh(y)) as u64, C::hlt => (sh(x) < sh(y)) as u64, C::hle => (sh(x) <= sh(y)) as u64,
        C::sitofp => (x as i64 as f64).to_bits(), C::uitofp => (x as f64).to_bits(), C::sitofh => uh(x as i64 as f32), C::uitofh => uh(x as f32),
        C::fptosi => sf(x) as i64 as u64, C::fptoui => sf(x) as u64, C::hptosi => sh(x) as i64 as u64, C::hptoui => sh(x) as u64,
        C::fpext => (sh(x) as f64).to_bits(), C::fptrunc => uh(sf(x) as f32),
        C::sadd_o => ops::over1(0, x, y) as u64, C::ssub_o => ops::over1(1, x, y) as u64, C::smul_o => ops::over1(2, x, y) as u64,
        C::uadd_o => ops::over1(3, x, y) as u64, C::usub_o => ops::over1(4, x, y) as u64, C::umul_o => ops::over1(5, x, y) as u64,
        _ => 0,
    }
}

#[inline(always)]
unsafe fn read(p: *const u8, w: u32) -> u64 { unsafe { match w { 8 => (p as *const u64).read_unaligned(), 4 => (p as *const u32).read_unaligned() as u64, 2 => (p as *const u16).read_unaligned() as u64, _ => *p as u64 } } }
#[inline(always)]
unsafe fn write(p: *mut u8, w: u32, x: u64) { unsafe { match w { 8 => (p as *mut u64).write_unaligned(x), 4 => (p as *mut u32).write_unaligned(x as u32), 2 => (p as *mut u16).write_unaligned(x as u16), _ => *p = x as u8 } } }

/// The first lane below `n` where `base + step * lane  OP  lim` is `want`, or `n`.
fn first_lane(op: u32, base: u64, step: u64, lim: u64, want: u64, n: usize) -> usize {
    let at = |l: usize| unsafe { scalar(op, base.wrapping_add(step.wrapping_mul(l as u64)), lim, 0) == want };
    if n == 0 || at(0) { return 0; }
    if op == C::eq as u32 || op == C::ne as u32 {
        if (op == C::eq as u32) != (want == 1) { return if step == 0 { n } else { 1.min(n) }; }
        if step == 0 { return n; }
        let (d, s) = (lim.wrapping_sub(base) as i64, step as i64);
        return if s != -1 && d % s == 0 && d / s >= 0 && ((d / s) as u64) < n as u64 { (d / s) as usize } else if s == -1 && d <= 0 && d.unsigned_abs() < n as u64 { d.unsigned_abs() as usize } else { n };
    }
    // An order test changes at most once, unless the numbers wrap.
    let end = (step as i64 as i128) * (n as i128 - 1);
    let unsigned = op == C::ult as u32 || op == C::ule as u32;
    let (from, lo, hi) = if unsigned { (base as i128, 0, u64::MAX as i128) } else { (base as i64 as i128, i64::MIN as i128, i64::MAX as i128) };
    if from + end < lo || from + end > hi { let mut l = 0; while l < n && !at(l) { l += 1; } return l; }
    if !at(n - 1) { return n; }
    let (mut a, mut b) = (0, n - 1);
    while a + 1 < b { let m = (a + b) / 2; if at(m) { b = m; } else { a = m; } }
    b
}
#[inline(always)] fn below(n: usize, w: usize) -> u64 { if n >= w * 64 + 64 { u64::MAX } else if n <= w * 64 { 0 } else { (1 << (n - w * 64)) - 1 } }

impl Machine {
    #[inline(always)] unsafe fn s(&self, i: u32) -> u64 { unsafe { **self.r.get_unchecked(i as usize) } }
    #[inline(always)] unsafe fn set(&mut self, i: u32, x: u64) { unsafe { **self.r.get_unchecked(i as usize) = x; } }
    #[inline(always)] unsafe fn bits(&self, i: u32) -> &[u64; W] { unsafe { &*(self.r[i as usize] as *const [u64; W]) } }
    #[inline(always)] unsafe fn bits_mut(&mut self, i: u32) -> &mut [u64; W] { unsafe { &mut *(self.r[i as usize] as *mut [u64; W]) } }

    /// Which lanes take part: below `n`, live, and with the guard's bit (0: no guard). `seq` is the place in the turn: the lane of the
    /// block's event does only what comes before it.
    unsafe fn mask(&self, guard: u32, seq: u32) -> [u64; W] { unsafe {
        let mut m = [0; W];
        let n = if !self.inner && self.ev && self.n == self.ev_lane + 1 && seq > self.ev_seq { self.n - 1 } else { self.n };
        let mut w = 0;
        while w * 64 < n { m[w] = below(n, w); if self.live != 0 { m[w] &= self.bits(self.live as u32)[w]; } if guard != 0 { m[w] &= self.bits(guard)[w]; } w += 1; }
        m
    } }
    /// Notes an event, if it comes before the one that is known.
    fn accept(&mut self, lane: usize, seq: u32, fail: bool, k: u32) {
        if !self.ev || lane < self.ev_lane || lane == self.ev_lane && seq < self.ev_seq { self.ev = true; self.ev_lane = lane; self.ev_seq = seq; self.ev_fail = fail; self.ev_k = k; }
    }
    unsafe fn put(&mut self, p: *mut u8, w: u32, x: u64) { unsafe { if self.logging { self.log.push((p, read(p, w), w)); } write(p, w, x); } }

    /// Runs the instructions from `pc` up to `end`.
    unsafe fn run(&mut self, pc: usize, end: usize) -> u32 { unsafe {
        let mut pc = pc;
        while pc < end {
            #[cfg(feature = "prof")] tick(pc);
            let i = &*(self.code.as_ptr().add(pc));
            pc += 1;
            let op = i[0];
            if op >= 1000 { let f = *self.t.get_unchecked(op as usize - 1000); f(self.r.as_ptr(), i, self.n); continue; }
            if op >= C::mov as u32 { let x = scalar(op, self.s(i[2]), self.s(i[3]), self.s(i[4])); self.set(i[1], x); continue; }
            match std::mem::transmute::<u32, C>(op) {
                C::ULOOP => {
                    let (n, inner, was) = (self.n, self.inner, (self.ev, self.ev_lane, self.ev_seq));
                    // A lane whose event comes before this loop takes no part in it.
                    if !inner && self.live == 0 && self.ev && n == self.ev_lane + 1 && i[2] > self.ev_seq { self.n = n - 1; if self.n == 0 { self.n = n; pc = i[1] as usize; continue; } }
                    self.inner = true;
                    let mut f;
                    loop { f = self.run(pc, i[1] as usize); if f != GO { break; } }
                    self.inner = inner;
                    // Only an event of this very loop ends its lane here; one that comes later in the turn doesn't.
                    self.n = if self.ev && self.live == 0 && was != (self.ev, self.ev_lane, self.ev_seq) { n.min(if inner { self.ev_lane } else { self.ev_lane + 1 }) } else { n };
                    if f == STOP { return f; }
                    if self.live == 0 && self.n == 0 && n > 0 { return LEFT; }
                    pc = i[1] as usize;
                }
                C::UIF => if (self.s(i[1]) != 0) != (i[2] != 0) { pc = i[3] as usize; }
                C::LEAVES => if i[1] == 0 || (self.s(i[1]) != 0) == (i[2] != 0) { if i[4] != 0 { self.set(i[4], i[3] as u64); } return LEFT; }
                C::FAILS => { self.site = i[3]; return STOP; }
                C::BLOCK => { let f = self.block(i, pc); if f != GO { return f; } pc = i[1] as usize; }
                C::CAPN => { let d = self.s(i[1]) as i64; if d > 0 && (d as usize) < self.n { self.n = d as usize; } }
                C::CAPU => { // a place that all lanes read, and one lane writes: nobody after that lane
                    let l = first_lane(C::eq as u32, self.s(i[1]), self.s(i[2]), self.s(i[3]), 1, self.n); if l < self.n { self.n = l + 1; }
                }
                C::REC => { if self.rec(i, pc) == STOP { return STOP; } pc = i[1] as usize; }
                C::CALLS => { self.calls(pc, i[1] as usize); pc = i[1] as usize; }
                C::HALT => return GO,
                C::EVB if self.fr.on => { // in a recursion: note the first lane of the loop that fails
                    let m = self.mask(0, 0); let mut w = 0; let root = self.fr.root[self.fr.depth].as_ptr();
                    while w * 64 < self.n {
                        let mut x = if i[1] == 0 { m[w] } else { m[w] & (if i[2] != 0 { self.bits(i[1])[w] } else { !self.bits(i[1])[w] }) };
                        while x != 0 {
                            let l = w * 64 + x.trailing_zeros() as usize; x &= x - 1; let b = *root.add(l) as usize;
                            match self.fr.fail { Some((c, _, k)) => { if k != i[6] { self.fr.mixed = true; } if b < c { self.fr.fail = Some((b, i[4], i[6])); } } None => self.fr.fail = Some((b, i[4], i[6])) }
                        }
                        w += 1;
                    }
                }
                C::EVB => {
                    let m = self.mask(0, 0); let mut w = 0;
                    while w * 64 < self.n {
                        let x = if i[1] == 0 { m[w] } else { m[w] & (if i[2] != 0 { self.bits(i[1])[w] } else { !self.bits(i[1])[w] }) };
                        if x != 0 {
                            let l = w * 64 + x.trailing_zeros() as usize;
                            let b = if self.bids.is_null() { l } else { *self.bids.add(l) as usize };
                            self.accept(b, i[5], i[3] != 0, i[4]);
                            if self.live != 0 { let live = self.bits_mut(self.live as u32); let mut any = 0; for v in 0..W { live[v] &= below(l, v); any |= live[v]; } if any == 0 { return LEFT; } }
                            else if self.inner { self.n = l; if l == 0 { return LEFT; } } else { self.n = self.n.min(self.ev_lane + 1); }
                            break;
                        }
                        w += 1;
                    }
                }
                C::EVA => {
                    let l = first_lane(i[1], self.s(i[2]), self.s(i[3]), self.s(i[4]), (i[5] & 1) as u64, self.n);
                    if l < self.n {
                        self.accept(l, i[7], i[5] & 2 != 0, i[6]);
                        if self.inner { self.n = l; if l == 0 { return LEFT; } } else { self.n = self.n.min(self.ev_lane + 1); }
                    }
                }
                C::VLOOP => { let was = (self.ev, self.ev_lane, self.ev_seq); self.vloop(i, pc); if self.ev && self.live == 0 && self.inner && was != (self.ev, self.ev_lane, self.ev_seq) { self.n = self.n.min(self.ev_lane); if self.n == 0 { return LEFT; } } pc = i[1] as usize; }
                C::ARM => { self.arm(i, pc); pc = i[1] as usize; }
                C::SCAT => {
                    let (d, v, one) = (self.r[i[1] as usize], self.r[i[2] as usize], i[4] & 1 != 0);
                    // Not among packed lanes: there a register may stand for a packed copy, which goes back at the end of the branch.
                    if self.aall && i[4] == 2 && self.saved.is_empty() { self.r.swap(i[1] as usize, i[2] as usize); continue; }
                    if self.apacked { let list = self.r[i[3] as usize]; for t in 0..self.n { *d.add(*list.add(t) as usize) = if one { *v } else { *v.add(t) }; } }
                    else { ops::blend(d, v, one, &self.amask, self.n); }
                }
                C::SHFT => { let (d, s, v) = (self.r[i[1] as usize], self.s(i[2]), self.r[i[3] as usize]); *d = s; if self.n > 1 { std::ptr::copy_nonoverlapping(v, d.add(1), self.n - 1); } }
                C::LVB => {
                    let live = self.live as u32; let mut any = 0; let mut rest = 0;
                    for w in 0..W { let x = self.bits(live)[w]; let y = if i[1] == 0 { x } else if i[2] != 0 { x & self.bits(i[1])[w] } else { x & !self.bits(i[1])[w] }; self.leaving[w] = y; any |= y; rest |= x & !y; }
                    if any != 0 {
                        self.gone.clear(); let c = self.cids;
                        for w in 0..W { let mut x = self.leaving[w]; while x != 0 { let l = w * 64 + x.trailing_zeros() as usize; x &= x - 1; self.gone.push((l as u32, if c.is_null() { l as u32 } else { *c.add(l) as u32 })); } }
                        self.run(pc, i[3] as usize); let gone = self.leaving; let b = self.bits_mut(live); for w in 0..W { b[w] &= !gone[w]; } if rest == 0 { return LEFT; } }
                    pc = i[3] as usize;
                }
                C::CAPV | C::CAPS | C::CAPB | C::CAPK => {
                    let (d, v) = (self.r[i[1] as usize], self.r[i[2] as usize]);
                    if op == C::CAPV as u32 { for &(l, to) in &self.gone { *d.add(to as usize) = *v.add(l as usize); } }
                    else if op == C::CAPS as u32 { for &(_, to) in &self.gone { *d.add(to as usize) = *v; } }
                    else if op == C::CAPK as u32 { if self.cids.is_null() { for w in 0..W { *d.add(w) |= self.leaving[w]; } } else { for &(_, to) in &self.gone { *d.add(to as usize / 64) |= 1 << (to % 64); } } }
                    else { for &(l, to) in &self.gone { let (l, to) = (l as usize, to as usize); let bit = *v.add(l / 64) >> (l % 64) & 1; let q = d.add(to / 64); *q = *q & !(1 << (to % 64)) | bit << (to % 64); } }
                }
                C::LASTV => { let x = *self.r[i[2] as usize].add(self.n - 1); self.set(i[1], x); }
                C::LASTB => { let l = self.n - 1; let x = self.bits(i[2])[l / 64] >> (l % 64) & 1; self.set(i[1], x); }
                C::LASTA => { let x = self.s(i[2]).wrapping_add(self.s(i[3]).wrapping_mul(self.n as u64 - 1)); self.set(i[1], x); }
                C::ADVA => { let x = self.s(i[2]).wrapping_add(self.s(i[3]).wrapping_mul(self.n as u64)); self.set(i[1], x); }
                C::SWAP => self.r.swap(i[1] as usize, i[2] as usize),
                C::CLRB => { *self.bits_mut(i[1]) = [0; W]; }
                C::IDX => { let (d, b, s) = (self.r[i[1] as usize], self.s(i[2]), self.s(i[3])); for l in 0..self.n { let x = if self.bids.is_null() { l as u64 } else { *self.bids.add(l) }; *d.add(l) = b.wrapping_add(s.wrapping_mul(x)); } }
                C::SER => {
                    let n = self.n; let mut l = 0;
                    while l < n { self.lane = l; if self.run(pc, i[1] as usize) == LEFT { break; } l += 1; }
                    pc = i[1] as usize;
                }
                C::LNA => { let x = self.s(i[2]).wrapping_add(self.s(i[3]).wrapping_mul(self.lane as u64)); self.set(i[1], x); }
                C::LDL => { let x = *self.r[i[2] as usize].add(self.lane); self.set(i[1], x); }
                C::LDB => { let l = self.lane; let x = *self.r[i[2] as usize].add(l / 64) >> (l % 64) & 1; self.set(i[1], x); }
                C::STL => { let x = self.s(i[2]); *self.r[i[1] as usize].add(self.lane) = x; }
                C::STB => { let (l, x) = (self.lane, self.s(i[2])); let q = self.r[i[1] as usize].add(l / 64); *q = *q & !(1 << (l % 64)) | x << (l % 64); }
                C::SEV => if (self.s(i[1]) != 0) == (i[2] != 0) {
                    let l = self.lane; self.accept(l, i[5], i[3] != 0, i[4]);
                    if self.ev_lane == l && self.ev_seq == i[5] { self.n = l + 1; return LEFT; }
                }
                C::LDC => self.load_run(i),
                C::LDG => {
                    let a = self.arr[i[2] as usize]; let (d, x) = (self.r[i[1] as usize], self.r[i[3] as usize]); let (esz, off, w) = (i[4] as usize, i[5] as usize, i[6]); let n = self.n;
                    macro_rules! go { ($t:ty) => {{ let mut l = 0;
                        while l + L <= n && ops::all_below(x.add(l), a.len as u64) { for k in 0..L { *d.add(l + k) = (a.p.add(*x.add(l + k) as usize * esz + off) as *const $t).read_unaligned() as u64; } l += L; }
                        while l < n { let j = *x.add(l) as usize; *d.add(l) = if j < a.len { (a.p.add(j * esz + off) as *const $t).read_unaligned() as u64 } else { 0 }; l += 1; } }}; }
                    match w { 8 => go!(u64), 4 => go!(u32), 2 => go!(u16), _ => go!(u8) }
                }
                C::LDS => { let a = self.arr[i[2] as usize]; let j = self.s(i[3]) as usize; let x = if j < a.len { read(a.p.add(j * i[4] as usize + i[5] as usize), i[6]) } else { 0 }; self.set(i[1], x); }
                C::STC | C::STG => self.store(i),
                C::STS => { let a = self.arr[i[2] as usize]; let j = self.s(i[3]) as usize; let x = self.s(i[1]); self.put(a.p.add(j * (i[4] & 0xffff) as usize + i[5] as usize), i[4] >> 16, x); }
                C::SSTS => if !(self.ev && self.lane == self.ev_lane && i[7] > self.ev_seq) {
                    let a = self.arr[i[2] as usize]; let j = self.s(i[3]) as usize; let x = self.s(i[1]); self.put(a.p.add(j * (i[4] & 0xffff) as usize + i[5] as usize), i[4] >> 16, x);
                }
                C::OUT => {
                    // The next instruction may write its column straight into the array, if whole vectors fit.
                    let a = self.arr[i[2] as usize]; let x = i[1] as usize;
                    self.r[x] = if self.n % L == 0 && !(self.ev && self.n == self.ev_lane + 1 && i[7] > self.ev_seq) { a.p.add(self.s(i[3]) as usize * 8) as *mut u64 } else { self.own[x] };
                }
                C::FLUSH => {
                    let a = self.arr[i[2] as usize]; let x = i[1] as usize;
                    if self.r[x] == self.own[x] { let n = if self.ev && self.n == self.ev_lane + 1 && i[7] > self.ev_seq { self.n - 1 } else { self.n }; std::ptr::copy_nonoverlapping(self.own[x], a.p.add(self.s(i[3]) as usize * 8) as *mut u64, n); }
                }
                C::OWN => { self.touch(i[1] as usize, self.s(i[2]) as i64, self.s(i[3]) as i64, i[4] != 0); if self.clash { return LEFT; } }
                C::BAND => { let (a, b) = (*self.bits(i[2]), *self.bits(i[3])); let d = self.bits_mut(i[1]); for w in 0..W { d[w] = a[w] & b[w]; } }
                C::BANDN => { let (a, b) = (*self.bits(i[2]), *self.bits(i[3])); let d = self.bits_mut(i[1]); for w in 0..W { d[w] = a[w] & !b[w]; } }
                C::BOR => { let (a, b) = (*self.bits(i[2]), *self.bits(i[3])); let d = self.bits_mut(i[1]); for w in 0..W { d[w] = a[w] | b[w]; } }
                C::BXOR => { let (a, b) = (*self.bits(i[2]), *self.bits(i[3])); let d = self.bits_mut(i[1]); for w in 0..W { d[w] = a[w] ^ b[w]; } }
                C::BNOT => { let a = *self.bits(i[2]); let d = self.bits_mut(i[1]); for w in 0..W { d[w] = !a[w]; } }
                C::BFILL => { let x = if self.s(i[2]) != 0 { u64::MAX } else { 0 }; *self.bits_mut(i[1]) = [x; W]; }
                C::CMPA => {
                    // The bits of `base + step * lane OP lim`, for lanes in their own order
                    let (b, s, m, n) = (self.s(i[3]), self.s(i[4]), self.s(i[5]), self.n); let d = self.bits_mut(i[1]); let mut w = 0;
                    while w * 64 < n { let mut x = 0; for l in w * 64..n.min(w * 64 + 64) { x |= scalar(i[2], b.wrapping_add(s.wrapping_mul(l as u64)), m, 0) << (l % 64); } d[w] = x; w += 1; }
                }
                C::FOLD => { let k = self.folds(pc - 1, end); if k > 1 || i[7] != 0 { pc += k - 1; } else { self.fold(i); } }
                C::GFOLD => { // only the lanes with the guard's bit
                    let mut x = self.s(i[1]); let v = self.r[i[2] as usize]; let m = self.mask(i[4], 0); let mut w = 0;
                    while w * 64 < self.n { let mut b = m[w]; while b != 0 { let l = w * 64 + b.trailing_zeros() as usize; b &= b - 1; x = scalar(i[3], x, *v.add(l), 0); } w += 1; }
                    self.set(i[1], x);
                }
                C::VFOLD => { // sums that may be added in any order: integers, or `@simd`
                    let mut x = self.s(i[1]); let v = self.r[i[2] as usize]; let n = self.n;
                    x = ops::any_order(i[3] == C::fadd as u32, i[3] == C::hadd as u32, x, v, n);
                    self.set(i[1], x);
                }
                _ => {}
            }
        }
        GO
    } }

    /// Up to four sums side by side, each in its own order: the additions of one wait for each other, but not for those of the next.
    /// What is added may be `a + b`, `a - b` or `a * b` (i[7] / 4 is 1, 2, 3; its low bits say which are the same for all lanes).
    unsafe fn folds(&mut self, at: usize, end: usize) -> usize { unsafe {
        let op = self.code[at][3]; let (mut k, mut kind) = (0, 0);
        while k < 4 && at + k < end {
            let i = &self.code[at + k]; if i[0] != C::FOLD as u32 || i[4] != 0 || i[3] != op { break; }
            let c = i[7] / 4; if c != 0 && kind != 0 && c != kind { break; } if c != 0 { kind = c; } k += 1;
        }
        if op != C::fadd as u32 || k < 2 && kind == 0 { return 1; }
        // A plain sum beside others: `v * 1`, `v + -0.0` and `v - 0.0` are `v`.
        static NEUTRAL: [f64; 4] = [0.0, -0.0, 0.0, 1.0]; let neutral = &NEUTRAL[kind as usize] as *const f64 as *mut u64;
        // The running values are plain locals: in an array they would go through memory at every step.
        macro_rules! go { ($f:expr, $($j:tt $x:ident $v:ident $w:ident $sv:ident $sw:ident),*) => {{
            $( let i = self.code[at + $j]; let mut $x = sf(self.s(i[1])); let ($v, $w) = (self.r[i[2] as usize], if i[7] == 0 { neutral } else { self.r[i[6] as usize] }); let ($sv, $sw) = ((i[7] & 1 ^ 1) as usize, if i[7] == 0 { 0 } else { (i[7] >> 1 & 1 ^ 1) as usize }); )*
            let n = self.n;
            if $( $sv == 1 && $sw == 1 )&&* { let mut l = 0; while l < n { $( $x += $f(sf(*$v.add(l)), $w.add(l)); )* l += 1; } }
            else { let mut l = 0; while l < n { $( $x += $f(sf(*$v.add(l * $sv)), $w.add(l * $sw)); )* l += 1; } }
            $( let i = self.code[at + $j]; self.set(i[1], $x.to_bits()); )*
        }}; }
        macro_rules! all { ($f:expr) => { match k {
            1 => go!($f, 0 x0 v0 w0 s0 t0), 2 => go!($f, 0 x0 v0 w0 s0 t0, 1 x1 v1 w1 s1 t1), 3 => go!($f, 0 x0 v0 w0 s0 t0, 1 x1 v1 w1 s1 t1, 2 x2 v2 w2 s2 t2),
            _ => go!($f, 0 x0 v0 w0 s0 t0, 1 x1 v1 w1 s1 t1, 2 x2 v2 w2 s2 t2, 3 x3 v3 w3 s3 t3) } }; }
        match kind { 0 => all!(|a: f64, _: *mut u64| a), 1 => all!(|a: f64, b: *mut u64| a + sf(*b)), 2 => all!(|a: f64, b: *mut u64| a - sf(*b)), _ => all!(|a: f64, b: *mut u64| a * sf(*b)) }
        k
    } }

    /// `s = s OP v[0] OP v[1] ..` in that order. With i[4], the running values go to a column too: before each step or after it.
    unsafe fn fold(&mut self, i: &[u32; 8]) { unsafe {
        let mut x = self.s(i[1]); let v = self.r[i[2] as usize]; let n = self.n; let op = i[3];
        macro_rules! go { ($f:expr) => {{ let mut l = 0; if i[4] == 0 { while l < n { x = $f(x, *v.add(l)); l += 1; } } else { let d = self.r[i[4] as usize]; if i[5] == 0 { while l < n { *d.add(l) = x; x = $f(x, *v.add(l)); l += 1; } } else { while l < n { x = $f(x, *v.add(l)); *d.add(l) = x; l += 1; } } } }}; }
        if op == C::fadd as u32 { go!(|x, y| (sf(x) + sf(y)).to_bits()) } else if op == C::fmul as u32 { go!(|x, y| (sf(x) * sf(y)).to_bits()) }
        else if op == C::hadd as u32 { go!(|x, y| uh(sh(x) + sh(y))) } else if op == C::add as u32 { go!(|x: u64, y| x.wrapping_add(y)) }
        else if op == C::fmax as u32 { go!(|x, y| ops::fmax1(sf(x), sf(y)).to_bits()) } else if op == C::fmin as u32 { go!(|x, y| ops::fmin1(sf(x), sf(y)).to_bits()) }
        else { go!(|x, y| scalar(op, x, y, 0)) }
        self.set(i[1], x);
    } }

    /// A run of elements `base + step * lane` into a column. Whole numbers of 8 bytes that lie side by side aren't copied.
    unsafe fn load_run(&mut self, i: &[u32; 8]) { unsafe {
        let a = self.arr[i[2] as usize]; let (base, step) = (self.s(i[3]), self.s(i[4]) as i64); let (esz, w, off) = ((i[5] & 0xffff) as i64, i[5] >> 16, (i[6] & 0x7fffffff) as usize); let n = self.n; let x = i[1] as usize;
        if n == 0 { return; }
        let last = (base as i64).wrapping_add(step.wrapping_mul(n as i64 - 1)) as u64;
        if (base as usize) < a.len && (last as usize) < a.len {
            let p = a.p.add(base as usize * esz as usize + off); let by = step * esz;
            if by == 8 && w == 8 {
                if i[6] >> 31 == 1 { if n % L == 0 || base as usize + (n + L - 1) / L * L <= a.len { self.r[x] = p as *mut u64; return; } self.r[x] = self.own[x]; }
                std::ptr::copy_nonoverlapping(p as *const u64, self.r[x], n); return;
            }
            if i[6] >> 31 == 1 { self.r[x] = self.own[x]; }
            let d = self.r[x];
            if by == 16 && w == 8 { ops::every_other(p as *const u64, d, n); return; }
            macro_rules! go { ($t:ty) => {{ let mut l = 0; if by == w as i64 { let q = p as *const $t; while l < n { *d.add(l) = q.add(l).read_unaligned() as u64; l += 1; } } else { while l < n { *d.add(l) = (p.offset(by as isize * l as isize) as *const $t).read_unaligned() as u64; l += 1; } } }}; }
            match w { 8 => go!(u64), 4 => go!(u32), 2 => go!(u16), _ => go!(u8) }
            return;
        }
        if i[6] >> 31 == 1 { self.r[x] = self.own[x]; }
        let d = self.r[x];
        for l in 0..n { let j = (base as i64).wrapping_add(step.wrapping_mul(l as i64)) as usize; *d.add(l) = if j < a.len { read(a.p.add(j * esz as usize + off), w) } else { 0 }; }
    } }

    /// STC: i = [op, value, arr, base, step, esz | w << 16, off | scalar << 31, seq]; the guard is in the instruction before (NOP).
    unsafe fn store(&mut self, i: &[u32; 8]) { unsafe {
        let a = self.arr[i[2] as usize]; let (esz, w, off, one) = ((i[5] & 0xffff) as i64, i[5] >> 16, (i[6] & 0x7fffffff) as usize, i[6] >> 31 == 1);
        let guard = (*(i as *const [u32; 8]).sub(1))[1]; let v = self.r[i[1] as usize];
        let run = i[0] == C::STC as u32;
        if run && guard == 0 && self.live == 0 && !self.logging {
            let n = if !self.inner && self.ev && self.n == self.ev_lane + 1 && i[7] > self.ev_seq { self.n - 1 } else { self.n };
            if n == 0 { return; }
            let p = a.p.offset(self.s(i[3]) as i64 as isize * esz as isize + off as isize); let by = self.s(i[4]) as i64 * esz;
            macro_rules! go { ($t:ty) => {{ let mut l = 0; if one { let x = *v as $t; if by == w as i64 { let q = p as *mut $t; while l < n { q.add(l).write_unaligned(x); l += 1; } } else { while l < n { (p.offset(by as isize * l as isize) as *mut $t).write_unaligned(x); l += 1; } } }
                else if by == w as i64 { let q = p as *mut $t; while l < n { q.add(l).write_unaligned(*v.add(l) as $t); l += 1; } } else { while l < n { (p.offset(by as isize * l as isize) as *mut $t).write_unaligned(*v.add(l) as $t); l += 1; } } }}; }
            match w { 8 => go!(u64), 4 => go!(u32), 2 => go!(u16), _ => go!(u8) }
            return;
        }
        let m = self.mask(guard, i[7]); let mut q = 0;
        while q * 64 < self.n {
            let mut x = m[q];
            while x != 0 {
                let l = q * 64 + x.trailing_zeros() as usize; x &= x - 1;
                let j = if run { let b = if self.bids.is_null() { l as u64 } else { *self.bids.add(l) }; self.s(i[3]).wrapping_add(self.s(i[4]).wrapping_mul(b)) } else { *self.r[i[3] as usize].add(l) };
                self.put(a.p.offset(j as i64 as isize * esz as isize + off as isize), w, if one { *v } else { *v.add(l) });
            }
            q += 1;
        }
    } }

    /// Notes that the block touches `base + step * lane` of array group `g`, and whether two lanes could meet there.
    fn touch(&mut self, g: usize, base: i64, step: i64, store: bool) {
        // Among packed lanes the numbers go up to the last lane of the whole block.
        let n = (if self.wide != 0 { self.wide } else { self.n }) as i64; let r = &mut self.ranges[g];
        if !r.any { *r = Range { any: true, stores: store, first: base, lo: base, hi: base, gcd: 0, step, mixed: false }; } else {
            r.stores |= store;
            if step != r.step { r.mixed = true; }
            r.lo = r.lo.min(base); r.hi = r.hi.max(base);
            let mut d = (base - r.first).unsigned_abs();
            if d != 0 && (r.gcd == 0 || d % r.gcd != 0) { let mut g = r.gcd; while d != 0 { (g, d) = (d, g % d); } r.gcd = g; }
        }
        let s = r.step.unsigned_abs();
        // Two lanes meet if two bases differ by `step` times 1 to n-1.
        let far = r.gcd == 0 || r.gcd >= s.saturating_mul(n as u64); let near = ((r.hi - r.lo) as u64) < s;
        if n > 1 && r.stores && (r.mixed || s == 0 || !(far || near)) { self.clash = true; }
    }

    /// Turns of a loop as lanes. i = [op, end, exits, latch, which, 1: may store before the end + 2: may have to start again]
    unsafe fn block(&mut self, i: &[u32; 8], pc: usize) -> u32 { unsafe {
        let (end, exits, latch) = (i[1] as usize, i[2] as usize, i[3] as usize);
        let mut cap = B; let mut limit = B; let around = (self.n, self.inner);
        let mut before: Vec<u64> = if i[5] != 0 { Vec::with_capacity(self.ns) } else { Vec::new() };
        loop {
            if i[5] != 0 { before.clear(); for k in 0..self.ns { before.push(*self.own[k]); } }
            self.n = cap; self.ev = false; self.inner = false; self.live = 0; self.bids = std::ptr::null(); self.cids = std::ptr::null(); self.clash = false;
            self.logging = i[5] & 1 != 0 && cap > 1; self.log.clear(); for r in self.ranges.iter_mut() { r.any = false; }
            self.halt = false;
            if self.run(pc, exits) == STOP || self.halt {
                // Something that the lanes can't do together: take back what was stored and go with half of them. If one lane alone can't, give up.
                while let Some((p, x, w)) = self.log.pop() { write(p, w, x); }
                self.halt = false; self.logging = false; for k in 0..before.len() { *self.own[k] = before[k]; }
                if cap == 1 { return STOP; }
                cap = (self.n.min(cap) / 2).max(1); limit = cap; continue;
            }
            if self.clash || self.logging && self.ev && !self.log.is_empty() {
                // Take back what was stored, and go only as far as nothing happens. One lane alone is always right.
                while let Some((p, x, w)) = self.log.pop() { write(p, w, x); }
                for k in 0..before.len() { *self.own[k] = before[k]; }
                if self.clash { limit = (cap / 4).max(1); cap = limit; } else { cap = self.ev_lane.max(1); if self.ev_lane == 0 { limit = 1; } }
                continue;
            }
            self.logging = false;
            if self.ev && self.n == self.ev_lane + 1 {
                if self.ev_fail { self.site = self.ev_k; return STOP; }
                if i[4] != 0 { self.set(i[4], self.ev_k as u64); }
                self.run(exits, latch); (self.n, self.inner) = around; self.ev = false; return GO;
            }
            self.run(latch, end);
            cap = if cap < limit { 1 } else { limit };
            if i[5] & 1 != 0 && cap == 1 && limit == B { limit = B; cap = if self.n < B && self.n > 1 { 1 } else { B }; }
        }
    } }

    /// A loop whose lanes leave at different turns, or a costly branch (one turn).
    /// i = [op, end, latch, pack list, guard bits, want + 2 * its place in the turn, live bits, ids]; `ids` and the two registers after it hold lane numbers.
    unsafe fn vloop(&mut self, i: &[u32; 8], pc: usize) { unsafe {
        let (n0, live0, bids0, cids0, inner0, left0, saved0) = (self.n, self.live, self.bids, self.cids, self.inner, self.leaving, self.saved.len());
        let was = (self.ev, self.ev_lane, self.ev_seq); let wide = self.wide; if wide == 0 { self.wide = n0; }
        let mut m = self.mask(0, i[5] >> 1); let mut count = 0;
        for w in 0..W { if i[4] != 0 { let g = self.bits(i[4])[w]; m[w] &= if i[5] & 1 != 0 { g } else { !g }; } count += m[w].count_ones() as usize; }
        if count == 0 { self.wide = wide; return; }
        let live = i[6]; *self.bits_mut(live) = m; self.live = live as usize; self.inner = true; self.cids = std::ptr::null();
        let (latch, pack, end) = (i[2] as usize, i[3] as usize, i[1] as usize);
        loop {
            if count * 4 <= self.n * 3 && self.n > L { self.pack(pack, end, i[7] as usize, count); }
            if self.run(pc, latch) != GO { break; }
            count = 0; for w in 0..W { count += self.bits(live)[w].count_ones() as usize; }
            if count == 0 { break; }
            self.run(latch, pack);
        }
        while self.saved.len() > saved0 { let (x, p) = self.saved.pop().unwrap(); self.r[x] = p; }
        self.wide = wide; self.n = n0; self.live = live0; self.bids = bids0; self.cids = cids0; self.inner = inner0; self.leaving = left0;
        if self.ev && was != (self.ev, self.ev_lane, self.ev_seq) {
            if live0 != 0 { // lanes from the event on are gone
                for l in 0..n0 { let b = if bids0.is_null() { l } else { *bids0.add(l) as usize }; if b >= self.ev_lane { let k = self.bits_mut(live0 as u32); k[l / 64] &= !(1 << (l % 64)); } }
            } else if !inner0 { self.n = self.n.min(self.ev_lane + 1); }
        }
    } }

    /// A costly branch, for the lanes that take it. i = [op, end, condition, want, pack list, lane numbers]. The lanes are moved to the
    /// front, unless most of them take it. Nothing in it has an effect but `SCAT`, which puts a result back to its lanes.
    unsafe fn arm(&mut self, i: &[u32; 8], pc: usize) { unsafe {
        let (n, live, around) = (self.n, self.live, (self.amask, self.apacked, self.aall)); let mut m = [0; W]; let mut count = 0; let mut w = 0;
        while w * 64 < n { let g = self.bits(i[2])[w]; let mut x = below(n, w) & if i[3] != 0 { g } else { !g }; if live != 0 { x &= self.bits(live as u32)[w]; } m[w] = x; count += x.count_ones() as usize; w += 1; }
        if count == 0 { return; }
        let wide = self.wide; if wide == 0 { self.wide = n; }
        let (pack, end) = (i[4] as usize, i[1] as usize);
        self.amask = m; self.aall = count == n;
        if count * 4 > n * 3 || n <= L || pack == end { self.apacked = false; self.run(pc, pack); } else {
            let list = self.r[i[5] as usize]; let mut c = 0;
            for w in 0..W { let mut x = m[w]; while x != 0 { *list.add(c) = (w * 64) as u64 + x.trailing_zeros() as u64; x &= x - 1; c += 1; } }
            let top = self.saved.len();
            for q in pack..end {
                let i = self.code[q]; let (x, y) = (i[1] as usize, i[2] as usize); let (p, d) = (self.r[x], self.r[y]);
                if i[0] == C::PK as u32 { for t in 0..count { *d.add(t) = *p.add(*list.add(t) as usize); } }
                else { let mut z = [0; W]; for t in 0..count { let l = *list.add(t) as usize; z[t / 64] |= (*p.add(l / 64) >> (l % 64) & 1) << (t % 64); } *(d as *mut [u64; W]) = z; }
                self.saved.push((x, p)); self.r[x] = d;
            }
            (self.n, self.live, self.apacked) = (count, 0, true);
            self.run(pc, pack);
            while self.saved.len() > top { let (x, p) = self.saved.pop().unwrap(); self.r[x] = p; }
            (self.n, self.live) = (n, live);
        }
        self.wide = wide;
        (self.amask, self.apacked, self.aall) = around;
    } }

    /// A recursion that writes nothing, started by all lanes that want it. i = [op, end, body, results, guard bits, want, seq, site for giving up].
    /// Calls of one depth share a frame, whoever made them. If one fails, the first lane that has a failing call is the event.
    unsafe fn rec(&mut self, i: &[u32; 8], pc: usize) -> u32 { unsafe {
        let (body, ret, end) = (i[2] as usize, i[3] as usize, i[1] as usize); let list = self.code[pc];
        let (n0, live0, inner0, around) = (self.n, self.live, self.inner, (self.amask, self.apacked, self.aall));
        let mut m = self.mask(0, i[6]); if i[4] != 0 { for w in 0..W { let g = self.bits(i[4])[w]; m[w] &= if i[5] != 0 { g } else { !g }; } }
        let mut who = Vec::with_capacity(B); for w in 0..W { let mut x = m[w]; while x != 0 { who.push(w * 64 + x.trailing_zeros() as usize); x &= x - 1; } }
        if who.is_empty() { return GO; }
        if self.fr.regs.is_empty() || self.fr.body.0 != body {
            self.fr.regs = (0..list[2] as usize).map(|k| { let e = self.code[list[1] as usize + k]; (e[1] as usize, e[2] != 0) }).collect();
            self.fr.place = vec![usize::MAX; self.r.len()]; for (k, &(r, _)) in self.fr.regs.iter().enumerate() { self.fr.place[r] = k; }
            self.fr.cells.clear(); self.fr.root.clear();
        }
        self.fr.body = (body, ret); self.fr.depth = 0; self.fr.calls = who.len() as u64; self.fr.fail = None; self.fr.mixed = false; self.fr.over = false;
        self.frame(0);
        for q in pc + 1..body { let a = self.code[q]; let (d, v) = (self.at(0, a[1]), self.r[a[2] as usize]); for (t, &l) in who.iter().enumerate() { *d.add(t) = if a[3] != 0 { *v } else { *v.add(l) }; } }
        for (t, &l) in who.iter().enumerate() { self.fr.root[0][t] = if self.bids.is_null() { l as u64 } else { *self.bids.add(l) }; }
        let old = self.pointers(); self.enter(0);
        self.fr.on = true; self.n = who.len(); self.live = 0; self.inner = true;
        self.run(body, ret);
        self.fr.on = false;
        let from: Vec<*mut u64> = (ret..end).map(|q| self.r[self.code[q][2] as usize]).collect();
        self.leave(&old); (self.n, self.live, self.inner) = (n0, live0, inner0); (self.amask, self.apacked, self.aall) = around;
        for (q, v) in (ret..end).zip(from) { let a = self.code[q]; let d = self.r[a[1] as usize]; for (t, &l) in who.iter().enumerate() { *d.add(l) = if a[3] != 0 { *v } else { *v.add(t) }; } }
        if self.fr.over || self.fr.mixed { self.site = i[7]; self.halt = true; return STOP; }
        if let Some((lane, k, _)) = self.fr.fail {
            self.accept(lane, i[6], true, k);
            if live0 != 0 { for l in 0..n0 { let b = if self.bids.is_null() { l } else { *self.bids.add(l) as usize }; if b >= self.ev_lane { let k = self.bits_mut(live0 as u32); k[l / 64] &= !(1 << (l % 64)); } } }
            else { self.n = self.n.min(if inner0 { self.ev_lane } else { self.ev_lane + 1 }); }
        }
        GO
    } }
    /// Room for the frame at this depth.
    fn frame(&mut self, depth: usize) { while self.fr.cells.len() <= depth { self.fr.cells.push(vec![0; self.fr.regs.len() * (B + 16) + 16]); self.fr.root.push(vec![0; B]); } }
    /// Where the frame at `depth` keeps a column.
    unsafe fn at(&mut self, depth: usize, reg: u32) -> *mut u64 { unsafe { self.fr.cells[depth].as_mut_ptr().add(self.fr.place[reg as usize] * (B + 16)) } }
    fn pointers(&self) -> Vec<(*mut u64, *mut u64)> { self.fr.regs.iter().map(|&(r, _)| (self.r[r], self.own[r])).collect() }
    fn leave(&mut self, old: &[(*mut u64, *mut u64)]) { for (k, &(p, q)) in old.iter().enumerate() { let r = self.fr.regs[k].0; self.r[r] = p; self.own[r] = q; } }
    unsafe fn enter(&mut self, depth: usize) { unsafe { for k in 0..self.fr.regs.len() { let r = self.fr.regs[k].0; let p = self.fr.cells[depth].as_mut_ptr().add(k * (B + 16)); self.r[r] = p; self.own[r] = p; } } }

    /// All calls that a frame makes at one point of the body, whoever makes them, in frames of 512, one after the other.
    unsafe fn calls(&mut self, from: usize, to: usize) { unsafe {
        let depth = self.fr.depth; let n = self.n; let around = (self.live, self.amask, self.apacked, self.aall);
        let mut list: Vec<(u32, u32)> = Vec::new(); let mut q = from;
        while q < to { let c = self.code[q]; let mut w = 0;
            while w * 64 < n { let g = if c[2] == 0 { u64::MAX } else if c[3] != 0 { self.bits(c[2])[w] } else { !self.bits(c[2])[w] }; let mut x = g & below(n, w); while x != 0 { list.push((q as u32, (w * 64) as u32 + x.trailing_zeros())); x &= x - 1; } w += 1; }
            q = c[1] as usize; }
        if list.is_empty() { return; }
        self.fr.calls += list.len() as u64;
        if depth + 1 >= DEEPEST || self.fr.calls > MOST || self.fr.over { self.fr.over = true; return; }
        self.frame(depth + 1); let old = self.pointers(); let (body, ret) = self.fr.body;
        for part in list.chunks(B) {
            // Runs of the same call site
            let mut a = 0;
            while a < part.len() {
                let site = part[a].0; let mut b = a; while b < part.len() && part[b].0 == site { b += 1; }
                let c = self.code[site as usize];
                for q in site as usize + 1..c[1] as usize { let e = self.code[q]; if e[0] != C::PASS as u32 { continue; }
                    let d = self.at(depth + 1, e[1]); let v = self.r[e[2] as usize]; for t in a..b { *d.add(t) = if e[3] != 0 { *v } else { *v.add(part[t].1 as usize) }; } }
                for t in a..b { self.fr.root[depth + 1][t] = self.fr.root[depth][part[t].1 as usize]; }
                a = b;
            }
            self.enter(depth + 1); self.fr.depth = depth + 1; self.n = part.len(); self.live = 0;
            self.run(body, ret);
            let c = self.code[from]; let sources: Vec<(u32, *mut u64)> = (from + 1..c[1] as usize).filter(|&q| self.code[q][0] == C::RESV as u32).map(|q| (self.code[q][4], self.r[self.code[q][2] as usize])).collect();
            self.leave(&old); self.fr.depth = depth;
            let mut a = 0;
            while a < part.len() {
                let site = part[a].0; let mut b = a; while b < part.len() && part[b].0 == site { b += 1; }
                let c = self.code[site as usize];
                for q in site as usize + 1..c[1] as usize { let e = self.code[q]; if e[0] != C::RESV as u32 { continue; }
                    let v = sources.iter().find(|x| x.0 == e[4]).unwrap().1; let d = self.r[e[1] as usize]; for t in a..b { *d.add(part[t].1 as usize) = if e[3] != 0 { *v } else { *v.add(t) }; } }
                a = b;
            }
            if self.fr.over { break; }
        }
        self.n = n; (self.live, self.amask, self.apacked, self.aall) = around;
    } }

    /// Moves the live lanes to the front.
    unsafe fn pack(&mut self, from: usize, to: usize, ids: usize, count: usize) { unsafe {
        let mut list = [0u16; B]; let mut c = 0; let m = *self.bits(self.live as u32);
        for w in 0..W { let mut x = m[w]; while x != 0 { list[c] = (w * 64) as u16 + x.trailing_zeros() as u16; x &= x - 1; c += 1; } }
        let list = &list[0..count];
        let first = self.cids.is_null(); let (c, b) = (self.r[ids], self.r[ids + 1]);
        if first {
            let outer = self.bids;
            for (t, &l) in list.iter().enumerate() { *c.add(t) = l as u64; *b.add(t) = if outer.is_null() { l as u64 } else { *outer.add(l as usize) }; }
            self.cids = c; self.bids = b;
        } else { for (t, &l) in list.iter().enumerate() { *c.add(t) = *c.add(l as usize); *b.add(t) = *b.add(l as usize); } }
        for pc in from..to {
            let i = self.code[pc]; let (x, y) = (i[1] as usize, i[2] as usize); let p = self.r[x]; let mut d = p;
            if y != 0 && first { self.saved.push((x, p)); d = self.r[y]; self.r[x] = d; }
            if i[0] == C::PK as u32 { for (t, &l) in list.iter().enumerate() { *d.add(t) = *p.add(l as usize); } }
            else { let s = *(p as *const [u64; W]); let q = &mut *(d as *mut [u64; W]); let mut z = [0; W]; for (t, &l) in list.iter().enumerate() { z[t / 64] |= (s[l as usize / 64] >> (l % 64) & 1) << (t % 64); } *q = z; }
        }
        self.n = count;
        let live = self.bits_mut(self.live as u32); for w in 0..W { live[w] = below(count, w); }
    } }
}

/// Makes a machine: numbers first (`ns`, starting with the constants), then sets of bits, then columns, in one numbering.
/// Register 0 is unused, so that 0 can mean "none".
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lanes_new(code: *const u32, len: usize, ns: usize, nb: usize, nv: usize, consts: *const u64, nc: usize, na: usize) -> *mut Machine { unsafe {
    let code: Vec<[u32; 8]> = std::slice::from_raw_parts(code as *const [u32; 8], len).to_vec();
    let gap = B + 16; let mut cells = vec![0u64; ns + 8 + nb * W + nv * gap + 64];
    let base = cells.as_mut_ptr(); let mut r = Vec::new();
    for k in 0..ns { r.push(base.add(k)); }
    for k in 0..nc { *base.add(1 + k) = *consts.add(k); }
    let at = base.add((ns + 7) / 8 * 8); for k in 0..nb { r.push(at.add(k * W)); }
    let at = at.add(nb * W); for k in 0..nv { r.push(at.add(k * gap)); }
    Box::into_raw(Box::new(Machine { code, t: ops::table().0, own: r.clone(), r, arr: vec![Arr { p: std::ptr::null_mut(), len: 0 }; na], _cells: cells, saved: Vec::new(),
        n: 1, live: 0, bids: std::ptr::null(), cids: std::ptr::null(), inner: false, leaving: [0; W], gone: Vec::with_capacity(B), ev: false, ev_lane: 0, ev_seq: 0, ev_fail: false, ev_k: 0, lane: 0, amask: [0; W], apacked: false, aall: false,
        log: Vec::new(), logging: false, clash: false, ranges: vec![Range::default(); na], site: 0, fr: Frames::default(), halt: false, ns, nc, wide: 0 }))
} }
static POISON: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
/// For tests: from now on all registers but the constants hold rubbish when a program starts, so that nothing can lean on an earlier run.
#[unsafe(no_mangle)]
pub extern "C" fn lanes_poison(on: bool) { POISON.store(on, std::sync::atomic::Ordering::Relaxed); }
impl Machine { unsafe fn poison(&mut self) { unsafe {
    let bad = 0xdead_beef_dead_beef; let at = self.own[0] as usize + (self.ns + 7) / 8 * 64; self.r.copy_from_slice(&self.own);
    for k in 1 + self.nc..self.ns { *self.own[k] = bad; }
    for c in self._cells.iter_mut() { if c as *mut u64 as usize >= at { *c = bad; } }
} } }
/// Runs it. Numbers `first ..` are the inputs. Gives 0, or 1 + the place where it failed or gave up.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lanes_run(m: *mut Machine, inputs: *const u64, first: usize, ni: usize, arrs: *const Arr, outs: *mut u64, regs: *const u32, no: usize) -> i64 { unsafe {
    let m = &mut *m;
    if POISON.load(std::sync::atomic::Ordering::Relaxed) { m.poison(); }
    for k in 0..ni { m.set((first + k) as u32, *inputs.add(k)); }
    for k in 0..m.arr.len() { m.arr[k] = *arrs.add(k); }
    m.n = 1; m.live = 0; m.inner = false; m.ev = false; m.logging = false; m.bids = std::ptr::null(); m.cids = std::ptr::null();
    let end = m.code.len();
    let f = m.run(0, end);
    for k in 0..no { *outs.add(k) = m.s(*regs.add(k)); }
    if f == STOP { 1 + m.site as i64 } else { 0 }
} }
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lanes_free(m: *mut Machine) { unsafe { drop(Box::from_raw(m)); } }
/// The names of all instructions with their numbers, for the translator: "name number\n".
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lanes_names(out: *mut u8, room: usize) -> usize { unsafe {
    let mut s = String::new();
    for (k, n) in NAMES.iter().enumerate() { s += &format!("{n} {k}\n"); }
    for (n, k) in ops::table().1 { s += &format!("v_{n} {}\n", k + 1000); }
    let b = s.as_bytes(); if b.len() <= room { std::ptr::copy_nonoverlapping(b.as_ptr(), out, b.len()); } b.len()
} }

/// For measuring: runs instruction `k` of the table `reps` times on 512 lanes of small numbers.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lanes_try(k: usize, reps: usize, x: u64) { unsafe {
    let t = ops::table().0; let mut c: Vec<Vec<u64>> = (0..7).map(|j| (0..B + 16).map(|l| x.wrapping_add((l + j) as u64)).collect()).collect();
    let r: Vec<*mut u64> = c.iter_mut().map(|v| v.as_mut_ptr()).collect(); let i = [0, 0, 1, 2, 3, 4, 5, 6];
    for _ in 0..reps { t[k](r.as_ptr(), std::hint::black_box(&i), B); }
} }

/// Built with `--cfg feature="prof"`: the time from the start of each instruction to that of the next, by place in the program.
#[cfg(feature = "prof")] pub static mut PROF: ([u64; 4096], u64, usize) = ([0; 4096], 0, 0);
#[cfg(feature = "prof")] #[inline(always)] #[allow(static_mut_refs)]
unsafe fn tick(pc: usize) { unsafe { let t: u64; std::arch::asm!("mrs {}, cntvct_el0", out(reg) t); PROF.0[PROF.2] += t - PROF.1; PROF.1 = t; PROF.2 = pc; } }
#[cfg(feature = "prof")] #[unsafe(no_mangle)] #[allow(static_mut_refs)]
pub unsafe extern "C" fn lanes_prof(out: *mut u64) { unsafe { for k in 0..4096 { *out.add(k) = PROF.0[k]; PROF.0[k] = 0; } let t: u64; std::arch::asm!("mrs {}, cntvct_el0", out(reg) t); PROF.1 = t; } }
