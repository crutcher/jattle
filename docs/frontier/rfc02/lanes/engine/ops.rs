//! The instructions on columns. One instruction is one loop over the lanes: it reads its operands at a lane and writes
//! its result at the same lane, and never looks at a neighbour. Fused instructions come in whole families, made by
//! macros from {add, subtract, multiply}, so none of them was chosen for a kernel.
use std::simd::prelude::*;
use std::simd::{Simd, StdFloat};

pub const L: usize = 8;
pub const B: usize = 512;
pub const W: usize = B / 64;
pub type V = Simd<f64, 8>;
pub type U = Simd<u64, 8>;
type I = Simd<i64, 8>;
type N = Simd<f32, 8>;
type H = Simd<u32, 8>;

/// Where the operands are, and where the result goes. An operand is a column, a set of bits, or one number for all lanes:
/// the instruction's variant says which, and the pointer table finds all three.
struct Args { p: [*const u64; 5], s: [u64; 5], d: *mut u64 }
impl Args {
    #[inline(always)]
    unsafe fn of<const K: usize>(r: *const *mut u64, i: &[u32; 8]) -> Args { unsafe {
        let p: [*const u64; 5] = [*r.add(i[2] as usize), *r.add(i[3] as usize), *r.add(i[4] as usize), *r.add(i[5] as usize), *r.add(i[6] as usize)];
        let one = |k: usize| if K >> k & 1 == 1 { *p[k] } else { 0 };
        Args { d: *r.add(i[1] as usize), s: [one(0), one(1), one(2), one(3), one(4)], p }
    } }
}
pub type F = unsafe fn(*const *mut u64, &[u32; 8], usize);

#[inline(always)] unsafe fn col(a: &Args, i: usize, q: usize) -> U { unsafe { (a.p[i].add(q) as *const U).read_unaligned() } }
#[inline(always)] unsafe fn put(a: &Args, q: usize, x: U) { unsafe { (a.d.add(q) as *mut U).write_unaligned(x) } }
#[inline(always)] unsafe fn u(a: &Args, i: usize, k: usize, q: usize) -> U { if k >> i & 1 == 1 { U::splat(a.s[i]) } else { unsafe { col(a, i, q) } } }
#[inline(always)] unsafe fn f(a: &Args, i: usize, k: usize, q: usize) -> V { V::from_bits(unsafe { u(a, i, k, q) }) }
#[inline(always)] unsafe fn h(a: &Args, i: usize, k: usize, q: usize) -> N { N::from_bits(unsafe { u(a, i, k, q) }.cast::<u32>()) }
#[inline(always)] fn wide(x: N) -> U { x.to_bits().cast::<u64>() }

macro_rules! lanes { ($a:ident, $n:ident, $q:ident, $e:expr) => {{ let mut $q = 0; while $q < $n { let z: U = $e; put($a, $q, z); $q += L; } }}; }
/// Results that are conditions go to a set of bits, one for each lane.
macro_rules! bits { ($a:ident, $n:ident, $q:ident, $e:expr) => {{
    let mut w = 0;
    while w * 64 < $n {
        let mut word = 0u64; let mut $q = w * 64; let end = $n.min($q + 64); let mut at = 0;
        while $q < end { word |= ($e.to_bitmask() as u64) << at; $q += L; at += 8; }
        *$a.d.add(w) = word; w += 1;
    }
}}; }

/// 0 add, 1 subtract, 2 multiply, 3 subtract the other way round, 4 divide
#[inline(always)] fn fo<const O: usize>(x: V, y: V) -> V { match O { 0 => x + y, 1 => x - y, 2 => x * y, 3 => y - x, _ => x / y } }
#[inline(always)] fn ho<const O: usize>(x: N, y: N) -> N { match O { 0 => x + y, 1 => x - y, 2 => x * y, 3 => y - x, _ => x / y } }
/// 64-bit products. ARM's vectors have only 32 by 32 bits, so they are put together from three of those.
#[inline(always)] fn mul(x: U, y: U) -> U {
    if cfg!(target_arch = "aarch64") {
        let (xl, yl, xh, yh): (H, H, H, H) = (x.cast(), y.cast(), (x >> U::splat(32)).cast(), (y >> U::splat(32)).cast());
        xl.cast::<u64>() * yl.cast::<u64>() + ((xh * yl + xl * yh).cast::<u64>() << U::splat(32))
    } else { x * y }
}
#[inline(always)] unsafe fn small(a: &Args, from: usize, to: usize) -> bool { unsafe { let mut all = U::splat(0); let mut q = from; while q < to { all |= col(a, 0, q); q += L; } all.reduce_or() < 1 << 50 } }
/// Quotient or remainder of whole numbers. If 64 of them are below 2^50 in size, doubles give the same. For one divisor `d` the quotient is
/// `trunc((|x| + 1/2) * (1/d))`: the exact value stays `1/(2d)` away from the next whole number, and the two roundings err by less.
unsafe fn divide<const S: bool, const R: bool, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe {
    let a = &Args::of::<K>(r, i); let half = 1u64 << 50; let one = K & 2 == 2;
    let inside = |x: u64| if S { x.wrapping_add(half) < 2 * half } else { x < half };
    let (off, lim) = (U::splat(if S { half } else { 0 }), !(if S { 2 * half - 1 } else { half - 1 }));
    let d = V::splat(if one { a.s[1] as i64 as f64 } else { 1.0 }); let inv = V::splat(1.0) / d; let (sign, h) = (U::splat(SIGN), U::splat(0.5f64.to_bits()));
    let known = (!one || a.s[1] != 0 && inside(a.s[1])) && (K & 1 == 0 || inside(a.s[0]));
    let mut from = 0;
    while from < n {
        let to = n.min(from + 64); let mut q = from; let mut all = U::splat(0);
        if !(one && K & 1 == 0) || a.s[1] >= half || !small(a, from, to) { while q < to { if K & 1 == 0 { all |= col(a, 0, q) + off; } if !one { all |= col(a, 1, q) + off; } q += L; } }
        q = from;
        if known && one && K & 1 == 0 && a.s[1] < half && all.reduce_or() == 0 {      // nothing is negative: no sign to look after
            let c = V::splat(0.5) * inv;
            while q < to {
                let x: V = col(a, 0, q).cast::<i64>().cast(); let t = x.mul_add(inv, c);
                put(a, q, (if R { x - t.trunc() * d } else { t }).cast::<i64>().cast()); q += L;
            }
        } else if known && all.reduce_or() & lim == 0 {
            while q < to {
                let x: V = u(a, 0, K, q).cast::<i64>().cast();
                let z = if one {
                    let t = (x + V::from_bits((x.to_bits() & sign) | h)) * inv;
                    if R { x - t.trunc() * d } else { t }
                } else { let y: V = col(a, 1, q).cast::<i64>().cast(); let t = x / y; if R { x - t.trunc() * y } else { t } };
                put(a, q, z.cast::<i64>().cast()); q += L;
            }
        } else {
            while q < to {
                let (x, y) = (if K & 1 == 1 { a.s[0] } else { *a.p[0].add(q) }, if one { a.s[1] } else { *a.p[1].add(q) });
                *a.d.add(q) = if y == 0 { 0 } else if S { let (x, y) = (x as i64, y as i64); (if R { x.wrapping_rem(y) } else { x.wrapping_div(y) }) as u64 } else if R { x % y } else { x / y }; q += 1;
            }
        }
        from = to;
    }
} }
/// As Julia's `min` and `max`: a NaN wins, and -0.0 is below 0.0.
#[cfg(target_arch = "aarch64")] use std::arch::aarch64::{vmaxq_f64, vminq_f64};
#[cfg(target_arch = "aarch64")] macro_rules! pairs { ($f:ident, $x:ident, $y:ident) => {{ let (a, b) = ($x.to_array(), $y.to_array()); let mut z = [0.0; 8]; unsafe { for k in 0..4 {
    let r = $f(std::mem::transmute::<[f64; 2], _>([a[2 * k], a[2 * k + 1]]), std::mem::transmute::<[f64; 2], _>([b[2 * k], b[2 * k + 1]])); let r: [f64; 2] = std::mem::transmute(r); z[2 * k] = r[0]; z[2 * k + 1] = r[1]; } } V::from_array(z) }}; }
#[cfg(target_arch = "aarch64")] #[inline(always)] fn least(x: V, y: V) -> V { pairs!(vminq_f64, x, y) }
#[cfg(target_arch = "aarch64")] #[inline(always)] fn most(x: V, y: V) -> V { pairs!(vmaxq_f64, x, y) }
#[cfg(not(target_arch = "aarch64"))] #[inline(always)] fn least(x: V, y: V) -> V { (x.is_nan() | x.simd_lt(y) | (x.simd_eq(y) & x.is_sign_negative())).select(x, y) }
#[cfg(not(target_arch = "aarch64"))] #[inline(always)] fn most(x: V, y: V) -> V { (x.is_nan() | x.simd_gt(y) | (x.simd_eq(y) & x.is_sign_positive())).select(x, y) }
const SIGN: u64 = 1 << 63;

/// 0 add, 1 subtract, 2 multiply, 3 and, 4 or, 5 xor, 6 shift left, 7 shift right, 8 the same with the sign
#[inline(always)] fn io<const O: usize>(x: U, y: U) -> U {
    match O {
        0 => x + y, 1 => x - y, 2 => mul(x, y), 3 => x & y, 4 => x | y, 5 => x ^ y,
        6 => y.simd_lt(U::splat(64)).select(x << (y & U::splat(63)), U::splat(0)),
        7 => y.simd_lt(U::splat(64)).select(x >> (y & U::splat(63)), U::splat(0)),
        _ => (x.cast::<i64>() >> y.simd_min(U::splat(63)).cast::<i64>()).cast::<u64>(),
    }
}

unsafe fn f2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, fo::<O>(f(a, 0, K, q), f(a, 1, K, q)).to_bits()) } }
unsafe fn h2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, wide(ho::<O>(h(a, 0, K, q), h(a, 1, K, q)))) } }
unsafe fn i2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, io::<O>(u(a, 0, K, q), u(a, 1, K, q))) } }
/// `(a O b) P c`
unsafe fn f3<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, fo::<P>(fo::<O>(f(a, 0, K, q), f(a, 1, K, q)), f(a, 2, K, q)).to_bits()) } }
unsafe fn h3<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, wide(ho::<P>(ho::<O>(h(a, 0, K, q), h(a, 1, K, q)), h(a, 2, K, q)))) } }
unsafe fn i3<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, io::<P>(io::<O>(u(a, 0, K, q), u(a, 1, K, q)), u(a, 2, K, q))) } }
/// `a P (b O c)` for the integer operations whose order matters
unsafe fn i3r<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, io::<P>(u(a, 0, K, q), io::<O>(u(a, 1, K, q), u(a, 2, K, q)))) } }
/// `((a O b) P c) Q d`
unsafe fn f4<const O: usize, const P: usize, const Q: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, fo::<Q>(fo::<P>(fo::<O>(f(a, 0, K, q), f(a, 1, K, q)), f(a, 2, K, q)), f(a, 3, K, q)).to_bits()) } }
/// `(a O b) P (c Q d)`
unsafe fn f22<const O: usize, const P: usize, const Q: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, fo::<P>(fo::<O>(f(a, 0, K, q), f(a, 1, K, q)), fo::<Q>(f(a, 2, K, q), f(a, 3, K, q))).to_bits()) } }
unsafe fn fma<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, f(a, 0, K, q).mul_add(f(a, 1, K, q), f(a, 2, K, q)).to_bits()) } }
unsafe fn hma<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, wide(h(a, 0, K, q).mul_add(h(a, 1, K, q), h(a, 2, K, q)))) } }
/// `fma(a, fma(b, c, d), e)`, two steps of a polynomial
unsafe fn fma2<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, { let z = f(a, 1, K, q).mul_add(f(a, 2, K, q), f(a, 3, K, q)); f(a, 0, K, q).mul_add(z, f(a, 4, K, q)).to_bits() }) } }

/// 0 lt, 1 le, 2 eq, 3 ne
macro_rules! cmpf { ($o:expr, $x:expr, $y:expr) => { match $o { 0 => $x.simd_lt($y), 1 => $x.simd_le($y), 2 => $x.simd_eq($y), _ => $x.simd_ne($y) } }; }
#[inline(always)] fn ci<const O: usize>(x: U, y: U) -> Mask<i64, 8> {
    let (s, t): (I, I) = (x.cast(), y.cast());
    match O { 0 => s.simd_lt(t), 1 => s.simd_le(t), 2 => x.simd_eq(y), 3 => x.simd_ne(y), 4 => x.simd_lt(y), _ => x.simd_le(y) }
}
unsafe fn cf2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, cmpf!(O, f(a, 0, K, q), f(a, 1, K, q))) } }
unsafe fn ch2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, cmpf!(O, h(a, 0, K, q), h(a, 1, K, q))) } }
unsafe fn ci2<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, ci::<O>(u(a, 0, K, q), u(a, 1, K, q))) } }
/// `(a P b) < c` and its like
unsafe fn cf3<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, cmpf!(O, fo::<P>(f(a, 0, K, q), f(a, 1, K, q)), f(a, 2, K, q))) } }
/// `a < b && c < d` and its like; with N the second is turned round
unsafe fn cff<const O: usize, const P: usize, const N: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, { let y = cmpf!(P, f(a, 2, K, q), f(a, 3, K, q)); cmpf!(O, f(a, 0, K, q), f(a, 1, K, q)) & if N == 1 { !y } else { y } }) } }
unsafe fn chh<const O: usize, const P: usize, const N: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); bits!(a, n, q, { let y = cmpf!(P, h(a, 2, K, q), h(a, 3, K, q)); cmpf!(O, h(a, 0, K, q), h(a, 1, K, q)) & if N == 1 { !y } else { y } }) } }
/// The smaller or larger of `a O b` and `c`, in this order and (m3r) with `c` first. Which NaN comes out depends on the order.
#[inline(always)] fn mo<const O: usize>(x: V, y: V) -> V { match O { 0 => x + y, 1 => x - y, 2 => x * y, 3 => x / y, 4 => least(x, y), _ => most(x, y) } }
unsafe fn m3<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, { let z = mo::<O>(f(a, 0, K, q), f(a, 1, K, q)); let c = f(a, 2, K, q); if P == 0 { least(z, c) } else { most(z, c) }.to_bits() }) } }
unsafe fn m3r<const O: usize, const P: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, { let z = mo::<O>(f(a, 1, K, q), f(a, 2, K, q)); let c = f(a, 0, K, q); if P == 0 { least(c, z) } else { most(c, z) }.to_bits() }) } }
/// `a < b ? c : d` and its like
unsafe fn sf<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, cmpf!(O, f(a, 0, K, q), f(a, 1, K, q)).select(u(a, 2, K, q), u(a, 3, K, q))) } }
unsafe fn si<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, ci::<O>(u(a, 0, K, q), u(a, 1, K, q)).select(u(a, 2, K, q), u(a, 3, K, q))) } }
/// Eight bits as eight conditions
#[inline(always)] fn spread(m: u8) -> Mask<i64, 8> { (U::splat(m as u64) & U::from_array([1, 2, 4, 8, 16, 32, 64, 128])).simd_ne(U::splat(0)) }
/// `bits ? a : b`. The bits are operand 2.
unsafe fn sel<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i);
    let m = a.p[2] as *const u8;
    lanes!(a, n, q, spread(*m.add(q / 8)).select(u(a, 0, K, q), u(a, 1, K, q)))
} }

#[inline(always)] pub unsafe fn all_below(x: *const u64, n: u64) -> bool { unsafe { (x as *const U).read_unaligned().simd_lt(U::splat(n)).all() } }
/// `d[l] = p[2 l]`. The last few go one by one, so that nothing past the last is read.
pub unsafe fn every_other(p: *const u64, d: *mut u64, n: usize) { unsafe {
    let mut q = 0;
    while q + L < n { let (a, b) = ((p.add(2 * q) as *const U).read_unaligned(), (p.add(2 * q + L) as *const U).read_unaligned()); (d.add(q) as *mut U).write_unaligned(simd_swizzle!(a, b, [0, 2, 4, 6, 8, 10, 12, 14])); q += L; }
    while q < n { *d.add(q) = *p.add(2 * q); q += 1; }
} }
/// `d = v` where the bit is set
pub unsafe fn blend(d: *mut u64, v: *const u64, one: bool, m: &[u64; W], n: usize) { unsafe {
    let m = m.as_ptr() as *const u8; let mut q = 0;
    while q < n { let x = if one { U::splat(*v) } else { (v.add(q) as *const U).read_unaligned() }; let p = d.add(q) as *mut U; p.write_unaligned(spread(*m.add(q / 8)).select(x, p.read_unaligned())); q += L; }
} }

macro_rules! one { ($name:ident, $a:ident, $q:ident, $e:expr) => { unsafe fn $name(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let $a = &Args::of::<0>(r, i); lanes!($a, n, $q, $e) } } }; }
macro_rules! two { ($name:ident, $x:ident, $y:ident, $e:expr) => { unsafe fn $name<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); lanes!(a, n, q, { let ($x, $y) = (u(a, 0, K, q), u(a, 1, K, q)); $e }) } } }; }
macro_rules! each2 { ($name:ident, $x:ident, $y:ident, $e:expr) => { unsafe fn $name<const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i); let mut q = 0; while q < n {
    let $x = if K & 1 == 1 { a.s[0] } else { *a.p[0].add(q) }; let $y = if K & 2 == 2 { a.s[1] } else { *a.p[1].add(q) }; *a.d.add(q) = $e; q += 1; } } } }; }
one!(neg, a, q, (-f(a, 0, 0, q)).to_bits());
one!(abs, a, q, f(a, 0, 0, q).abs().to_bits());
one!(sqrt, a, q, f(a, 0, 0, q).sqrt().to_bits());
one!(floor, a, q, f(a, 0, 0, q).floor().to_bits());
one!(ceil, a, q, f(a, 0, 0, q).ceil().to_bits());
one!(trunc, a, q, f(a, 0, 0, q).trunc().to_bits());
one!(rint, a, q, f(a, 0, 0, q).round_ties_even().to_bits());
one!(hneg, a, q, wide(-h(a, 0, 0, q)));
one!(habs, a, q, wide(h(a, 0, 0, q).abs()));
one!(hsqrt, a, q, wide(h(a, 0, 0, q).sqrt()));
one!(hfloor, a, q, wide(h(a, 0, 0, q).floor()));
one!(hceil, a, q, wide(h(a, 0, 0, q).ceil()));
one!(htrunc, a, q, wide(h(a, 0, 0, q).trunc()));
one!(hrint, a, q, wide(h(a, 0, 0, q).round_ties_even()));
one!(sitofp, a, q, col(a, 0, q).cast::<i64>().cast::<f64>().to_bits());
one!(uitofp, a, q, col(a, 0, q).cast::<f64>().to_bits());
one!(sitofh, a, q, wide(col(a, 0, q).cast::<i64>().cast::<f32>()));
one!(uitofh, a, q, wide(col(a, 0, q).cast::<f32>()));
one!(fptosi, a, q, f(a, 0, 0, q).cast::<i64>().cast::<u64>());
one!(fptoui, a, q, f(a, 0, 0, q).cast::<u64>());
one!(hptosi, a, q, h(a, 0, 0, q).cast::<i64>().cast::<u64>());
one!(hptoui, a, q, h(a, 0, 0, q).cast::<u64>());
one!(fpext, a, q, h(a, 0, 0, q).cast::<f64>().to_bits());
one!(fptrunc, a, q, wide(f(a, 0, 0, q).cast::<f32>()));
one!(copy, a, q, col(a, 0, q));
one!(ctpop, a, q, col(a, 0, q).count_ones());
one!(ctlz, a, q, col(a, 0, q).leading_zeros());
one!(cttz, a, q, col(a, 0, q).trailing_zeros());
one!(bswap, a, q, col(a, 0, q).swap_bytes());
one!(bitrev, a, q, col(a, 0, q).reverse_bits());
two!(fmin, x, y, least(V::from_bits(x), V::from_bits(y)).to_bits());
two!(fmax, x, y, most(V::from_bits(x), V::from_bits(y)).to_bits());
two!(copysign, x, y, (x & U::splat(!SIGN)) | (y & U::splat(SIGN)));
each2!(hcopysign, x, y, f32::from_bits(x as u32).copysign(f32::from_bits(y as u32)).to_bits() as u64);
each2!(hmin, x, y, hmin1(f32::from_bits(x as u32), f32::from_bits(y as u32)).to_bits() as u64);
each2!(hmax, x, y, hmax1(f32::from_bits(x as u32), f32::from_bits(y as u32)).to_bits() as u64);
/// As Julia's `min` and `max`: a NaN wins, and -0.0 is below 0.0.
#[inline(always)] pub fn fmin1(x: f64, y: f64) -> f64 { if x.is_nan() { x } else if y.is_nan() { y } else if x < y || (x == y && x.is_sign_negative()) { x } else { y } }
#[inline(always)] pub fn fmax1(x: f64, y: f64) -> f64 { if x.is_nan() { x } else if y.is_nan() { y } else if x > y || (x == y && x.is_sign_positive()) { x } else { y } }
#[inline(always)] pub fn hmin1(x: f32, y: f32) -> f32 { if x.is_nan() { x } else if y.is_nan() { y } else if x < y || (x == y && x.is_sign_negative()) { x } else { y } }
#[inline(always)] pub fn hmax1(x: f32, y: f32) -> f32 { if x.is_nan() { x } else if y.is_nan() { y } else if x > y || (x == y && x.is_sign_positive()) { x } else { y } }

/// Overflow of a 64-bit operation, as bits: 0 sadd, 1 ssub, 2 smul, 3 uadd, 4 usub, 5 umul
#[inline(always)] pub fn over1(o: usize, x: u64, y: u64) -> bool { match o { 0 => (x as i64).overflowing_add(y as i64).1, 1 => (x as i64).overflowing_sub(y as i64).1, 2 => (x as i64).overflowing_mul(y as i64).1, 3 => x.overflowing_add(y).1, 4 => x < y, _ => x.overflowing_mul(y).1 } }
unsafe fn over<const O: usize, const K: usize>(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<K>(r, i);
    let mut w = 0;
    while w * 64 < n { let mut word = 0; let mut q = w * 64; while q < n.min(w * 64 + 64) {
        let x = if K & 1 == 1 { a.s[0] } else { *a.p[0].add(q) }; let y = if K & 2 == 2 { a.s[1] } else { *a.p[1].add(q) };
        word |= (over1(O, x, y) as u64) << (q % 64); q += 1; } *a.d.add(w) = word; w += 1; }
} }
/// Conditions as numbers 0 and 1, and back
unsafe fn b2v(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<0>(r, i); let m = a.p[0] as *const u8; lanes!(a, n, q, spread(*m.add(q / 8)).select(U::splat(1), U::splat(0))) } }
unsafe fn v2b(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<0>(r, i); bits!(a, n, q, col(a, 0, q).simd_ne(U::splat(0))) } }
unsafe fn splat(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<1>(r, i); lanes!(a, n, q, U::splat(a.s[0])) } }
/// `s0 + lane * s1`
unsafe fn iota(r: *const *mut u64, i: &[u32; 8], n: usize) { unsafe { let a = &Args::of::<3>(r, i);
    let step = U::splat(a.s[1]); let mut x = U::splat(a.s[0]) + U::from_array([0, 1, 2, 3, 4, 5, 6, 7]) * step; let by = step * U::splat(8);
    lanes!(a, n, q, { let y = x; x += by; y })
} }

macro_rules! k3 { ($t:ident, $f:ident, [$($p:tt)*] $($o:tt)?) => { $t.push($f::<$($p,)* $($o,)? 0>); $t.push($f::<$($p,)* $($o,)? 1>); $t.push($f::<$($p,)* $($o,)? 2>); }; }
macro_rules! k8 { ($t:ident, $f:ident, [$($p:tt)*] $($o:tt)?) => { $t.push($f::<$($p,)* $($o,)? 0>); $t.push($f::<$($p,)* $($o,)? 1>); $t.push($f::<$($p,)* $($o,)? 2>); $t.push($f::<$($p,)* $($o,)? 3>); $t.push($f::<$($p,)* $($o,)? 4>); $t.push($f::<$($p,)* $($o,)? 5>); $t.push($f::<$($p,)* $($o,)? 6>); $t.push($f::<$($p,)* $($o,)? 7>); }; }
macro_rules! k16 { ($t:ident, $f:ident, [$($p:tt)*] $($o:tt)?) => { $t.push($f::<$($p,)* $($o,)? 0>); $t.push($f::<$($p,)* $($o,)? 1>); $t.push($f::<$($p,)* $($o,)? 2>); $t.push($f::<$($p,)* $($o,)? 3>); $t.push($f::<$($p,)* $($o,)? 4>); $t.push($f::<$($p,)* $($o,)? 5>); $t.push($f::<$($p,)* $($o,)? 6>); $t.push($f::<$($p,)* $($o,)? 7>); $t.push($f::<$($p,)* $($o,)? 8>); $t.push($f::<$($p,)* $($o,)? 9>); $t.push($f::<$($p,)* $($o,)? 10>); $t.push($f::<$($p,)* $($o,)? 11>); $t.push($f::<$($p,)* $($o,)? 12>); $t.push($f::<$($p,)* $($o,)? 13>); $t.push($f::<$($p,)* $($o,)? 14>); $t.push($f::<$($p,)* $($o,)? 15>); }; }
macro_rules! o { ($m:ident, $t:ident, $f:ident, $p:tt, [$($o:tt)*]) => { $( $m!($t, $f, $p $o); )* }; }

/// All instructions, and the names under which the translator finds them: `NAME` at the first of its family.
pub fn table() -> (Vec<F>, Vec<(&'static str, usize)>) {
    let mut t: Vec<F> = Vec::new(); let mut names = Vec::new();
    macro_rules! at { ($s:expr) => { names.push(($s, t.len())) }; }
    macro_rules! ones { ($($f:ident)*) => { $( at!(stringify!($f)); t.push($f); )* }; }
    ones!(neg abs sqrt floor ceil trunc rint hneg habs hsqrt hfloor hceil htrunc hrint sitofp uitofp sitofh uitofh fptosi fptoui hptosi hptoui fpext fptrunc copy ctpop ctlz cttz bswap bitrev b2v v2b splat iota);
    at!("f2"); o!(k3, t, f2, [], [0 1 2 3 4]);
    at!("h2"); o!(k3, t, h2, [], [0 1 2 3 4]);
    at!("i2"); o!(k3, t, i2, [], [0 1 2 3 4 5 6 7 8]);
    macro_rules! twos { ($($f:ident)*) => { $( at!(stringify!($f)); k3!(t, $f, []); )* }; }
    macro_rules! divs { ($($n:tt $s:tt $r:tt)*) => { $( at!($n); k3!(t, divide, [$s $r]); )* }; }
    divs!("sdiv" true false "udiv" false false "srem" true true "urem" false true);
    twos!(fmin fmax copysign hcopysign hmin hmax);
    at!("over"); o!(k3, t, over, [], [0 1 2 3 4 5]);
    at!("f3"); o!(k8, t, f3, [0], [0 1 2 3]); o!(k8, t, f3, [1], [0 1 2 3]); o!(k8, t, f3, [2], [0 1 2 3]);
    at!("h3"); o!(k8, t, h3, [0], [0 1 2 3]); o!(k8, t, h3, [1], [0 1 2 3]); o!(k8, t, h3, [2], [0 1 2 3]);
    macro_rules! i3s { ($f:ident, $($o:tt)*) => { $( o!(k8, t, $f, [$o], [0 1 2 3 4 5 6 7 8]); )* }; }
    at!("i3"); i3s!(i3, 0 1 2 3 4 5 6 7 8);
    at!("i3r"); i3s!(i3r, 0 1 2 3 4 5 6 7 8);
    macro_rules! f4s { ($f:ident, $q:tt, $(($a:tt $b:tt))*) => { $( o!(k16, t, $f, [$a $b], $q); )* }; }
    at!("f4"); f4s!(f4, [0 1 2 3], (0 0) (0 1) (0 2) (0 3) (1 0) (1 1) (1 2) (1 3) (2 0) (2 1) (2 2) (2 3));
    at!("f22"); f4s!(f22, [0 1 2], (0 0) (0 1) (0 2) (1 0) (1 1) (1 2) (2 0) (2 1) (2 2));
    at!("fma"); k8!(t, fma, []);
    at!("hma"); k8!(t, hma, []);
    at!("fma2"); macro_rules! f2s { ($($k:tt)*) => { $( t.push(fma2::<$k>); )* }; } f2s!(0 4 8 12 16 20 24 28);
    at!("cf2"); o!(k3, t, cf2, [], [0 1 2 3]);
    at!("ch2"); o!(k3, t, ch2, [], [0 1 2 3]);
    at!("ci2"); o!(k3, t, ci2, [], [0 1 2 3 4 5]);
    at!("cf3"); o!(k8, t, cf3, [0], [0 1 2]); o!(k8, t, cf3, [1], [0 1 2]); o!(k8, t, cf3, [2], [0 1 2]); o!(k8, t, cf3, [3], [0 1 2]);
    macro_rules! pairs2 { ($f:ident, $(($a:tt $b:tt $c:tt))*) => { $( k16!(t, $f, [$a $b $c]); )* }; }
    at!("cff"); pairs2!(cff, (0 0 0) (0 0 1) (0 1 0) (0 1 1) (0 2 0) (0 2 1) (1 0 0) (1 0 1) (1 1 0) (1 1 1) (1 2 0) (1 2 1) (2 0 0) (2 0 1) (2 1 0) (2 1 1) (2 2 0) (2 2 1));
    at!("chh"); pairs2!(chh, (0 0 0) (0 0 1) (0 1 0) (0 1 1) (0 2 0) (0 2 1) (1 0 0) (1 0 1) (1 1 0) (1 1 1) (1 2 0) (1 2 1) (2 0 0) (2 0 1) (2 1 0) (2 1 1) (2 2 0) (2 2 1));
    macro_rules! m3s { ($f:ident, $($o:tt)*) => { $( o!(k8, t, $f, [$o], [0 1]); )* }; }
    at!("m3"); m3s!(m3, 0 1 2 3 4 5); at!("m3r"); m3s!(m3r, 0 1 2 3 4 5);
    at!("sf"); o!(k16, t, sf, [], [0 1 2 3]);
    at!("si"); o!(k16, t, si, [], [0 1 2 3 4 5]);
    at!("sel"); t.push(sel::<0>); t.push(sel::<1>); t.push(sel::<2>); t.push(sel::<3>);
    (t, names)
}
/// A sum whose order is free: eight at a time.
pub unsafe fn any_order(double: bool, single: bool, x: u64, v: *const u64, n: usize) -> u64 { unsafe {
    let whole = n / L * L; let mut q = 0;
    if double { let mut s = V::splat(-0.0); while q < whole { s += V::from_bits((v.add(q) as *const U).read_unaligned()); q += L; } let mut t = f64::from_bits(x); if whole > 0 { t += s.reduce_sum(); } while q < n { t += f64::from_bits(*v.add(q)); q += 1; } t.to_bits() }
    else if single { let mut s = N::splat(-0.0); while q < whole { s += N::from_bits((v.add(q) as *const U).read_unaligned().cast::<u32>()); q += L; } let mut t = f32::from_bits(x as u32); if whole > 0 { t += s.reduce_sum(); } while q < n { t += f32::from_bits(*v.add(q) as u32); q += 1; } t.to_bits() as u64 }
    else { let mut s = U::splat(0); while q < whole { s += (v.add(q) as *const U).read_unaligned(); q += L; } let mut t = x.wrapping_add(s.reduce_sum()); while q < n { t = t.wrapping_add(*v.add(q)); q += 1; } t }
} }
