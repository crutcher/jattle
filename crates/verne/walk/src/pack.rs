//! Bytes as one short line of text and back: a small compressor, a check, and letters that survive a paste.
//!
//! The compressor predicts each bit from the bytes before it (orders 1 to 4 and 6, and the word so far), mixes the
//! guesses, and codes the bit with an arithmetic coder. It starts out having read `PRIMER`, a page of Julia, so that
//! even 30 lines come out small. It is slow (about a megabyte a second at best) and only meant for a pasted line.

const PRIMER: &[u8] = b"# The first of the numbers.\nmutable struct Point\n    x\n    y\nend\nstruct Pair\n    a::Int64\n    b::Float64\nend\nabstract type Shape end\nfunction area(s, n)\n    total = 0\n    i = 1\n    while i <= n\n        total = total + i\n        i = i + 1\n    end\n    return total\nend\nfunction add!(p, day)\n    p.x = p.x + 1\n    p.y = values[day]\n    p\nend\nfor i in 1:10\n    if i % 2 == 0\n        println(\"even: \", i)\n    elseif i > 5\n        println(\"big \", i, \" of \", n, \".\")\n    else\n        print(i, \", \")\n    end\nend\nlet x = 1, y = 2\n    println(x + y)\nend\nf(x) = x * 2 + 1\ng = x -> x + 1\nglobal count += 1\nwhile true\n    count > 3 && break\n    count == 2 || continue\nend\nnothing true false (1, 2.5, 3) :name \"text $x\" === !== != >= && || length(xs) string(a, b) Int64 Float64 Bool Any\nfunction main()\n    println(\"done\")\nend\nmain()\n";

fn squash(d: i32) -> i32 {
    const T: [i32; 33] = [
        1, 2, 3, 6, 10, 16, 27, 45, 73, 120, 194, 310, 488, 747, 1101, 1546, 2047, 2549, 2994, 3348, 3607, 3785, 3901, 3975, 4024, 4050, 4068, 4079, 4085, 4089, 4092,
        4093, 4094,
    ];
    if d > 2047 {
        return 4095;
    }
    if d < -2047 {
        return 0;
    }
    let w = d & 127;
    let k = ((d >> 7) + 16) as usize;
    (T[k] * (128 - w) + T[k + 1] * w + 64) >> 7
}

const SEEN: usize = 7;
const BITS: u32 = 18;

struct Model {
    stretch: Vec<i32>,
    /// A guess for each hashed context: 22 bits of probability, 10 of count.
    guess: Vec<Vec<u32>>,
    weights: Vec<i32>,
    /// The bytes before, the latest lowest; and the letters of the word so far, hashed.
    before: u64,
    word: u32,
    /// The bits of this byte so far, after a 1.
    part: u32,
    slots: [usize; SEEN],
    inputs: [i32; SEEN],
    contexts: [u32; SEEN],
    pr: i32,
}

fn hash(a: u32, b: u32) -> u32 {
    let h = a.wrapping_mul(0x2c1b_3c6d).wrapping_add(b.wrapping_add(1).wrapping_mul(0x9e37_79b1));
    h ^ (h >> 15)
}

impl Model {
    fn new() -> Model {
        let mut stretch = vec![2047; 4096];
        let mut pi = 0usize;
        for x in -2047..=2047 {
            let v = squash(x) as usize;
            while pi <= v {
                stretch[pi] = x;
                pi += 1;
            }
        }
        let mut m = Model {
            stretch,
            guess: (0..SEEN).map(|_| vec![1u32 << 31; 1 << BITS]).collect(),
            weights: vec![(1 << 16) / 3; SEEN * 256],
            before: 0,
            word: 0,
            part: 1,
            slots: [0; SEEN],
            inputs: [0; SEEN],
            contexts: [0; SEEN],
            pr: 2048,
        };
        m.new_byte();
        m.predict();
        for b in PRIMER {
            for i in (0..8).rev() {
                m.learn((*b as i32 >> i) & 1);
            }
        }
        m
    }

    fn new_byte(&mut self) {
        let c = self.before;
        self.contexts = [
            0,
            hash(1, (c & 0xff) as u32),
            hash(2, (c & 0xffff) as u32),
            hash(3, (c & 0xff_ffff) as u32),
            hash(4, (c & 0xffff_ffff) as u32),
            hash(hash(6, (c & 0xffff_ffff) as u32), ((c >> 32) & 0xffff) as u32),
            hash(hash(7, self.word), 0),
        ];
    }

    fn predict(&mut self) {
        let row = self.part as usize * SEEN;
        let mut sum: i64 = 0;
        for i in 0..SEEN {
            let h = if i == 0 { self.part } else { hash(self.contexts[i], self.part) };
            let slot = (h & ((1 << BITS) - 1)) as usize;
            self.slots[i] = slot;
            self.inputs[i] = self.stretch[(self.guess[i][slot] >> 20) as usize];
            sum += self.inputs[i] as i64 * self.weights[row + i] as i64;
        }
        self.pr = squash((sum >> 16).clamp(-2047, 2047) as i32).clamp(1, 4094);
    }

    /// The bit that came, 0 or 1.
    fn learn(&mut self, bit: i32) {
        let row = self.part as usize * SEEN;
        let err = ((bit << 12) - self.pr) * 10;
        for i in 0..SEEN {
            self.weights[row + i] += (self.inputs[i] * err + 0x8000) >> 16;
            let g = &mut self.guess[i][self.slots[i]];
            let count = *g & 1023;
            let p = (*g >> 10) as i64;
            let to = (bit as i64) << 22;
            // The first times count for much, the later ones for less.
            let new = (p + (to - p) * 2 / (2 * count as i64 + 3)).clamp(0, (1 << 22) - 1);
            *g = ((new as u32) << 10) | (if count < 255 { count + 1 } else { count });
        }
        self.part = self.part * 2 + bit as u32;
        if self.part >= 256 {
            let b = (self.part & 255) as u8;
            self.part = 1;
            self.before = (self.before << 8) | b as u64;
            self.word = if b.is_ascii_alphanumeric() || b == b'_' || b >= 128 { hash(self.word, b as u32) } else { 0 };
            self.new_byte();
        }
        self.predict();
    }
}

fn put_len(mut n: usize, out: &mut Vec<u8>) {
    while n >= 128 {
        out.push((n % 128) as u8 + 128);
        n /= 128;
    }
    out.push(n as u8);
}

/// Its length, then its bits.
pub fn compress(bytes: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    put_len(bytes.len(), &mut out);
    let mut m = Model::new();
    let (mut lo, mut hi) = (0u32, u32::MAX);
    for b in bytes {
        for i in (0..8).rev() {
            let bit = (*b as i32 >> i) & 1;
            let mid = lo + ((hi - lo) >> 12) * m.pr as u32;
            if bit == 1 { hi = mid } else { lo = mid + 1 }
            m.learn(bit);
            while (lo ^ hi) & 0xff00_0000 == 0 {
                out.push((hi >> 24) as u8);
                lo <<= 8;
                hi = (hi << 8) | 255;
            }
        }
    }
    // The fewest bytes that name a number between the two, with zeros after them.
    for k in 1..=4u32 {
        let unit = 32 - 8 * k;
        let top = if lo == 0 { 0 } else { ((lo - 1) >> unit) as u64 + 1 };
        let x = top << unit;
        if x <= hi as u64 {
            for j in 0..k {
                out.push((x >> (24 - 8 * j)) as u8);
            }
            break;
        }
    }
    while out.len() > 1 && out[out.len() - 1] == 0 {
        out.pop();
    }
    out
}

pub fn expand(packed: &[u8]) -> Option<Vec<u8>> {
    let mut at = 0;
    let mut len = 0usize;
    let mut shift = 0;
    loop {
        let b = *packed.get(at)? as usize;
        at += 1;
        len |= (b % 128) << shift;
        shift += 7;
        if b < 128 {
            break;
        }
        if shift > 28 {
            return None;
        }
    }
    // A bit costs at least a 2,900th of a bit, so a much longer length is a lie.
    if len > packed.len() * 3000 + 4000 {
        return None;
    }
    let mut m = Model::new();
    let (mut lo, mut hi) = (0u32, u32::MAX);
    let mut x = 0u32;
    let mut read = |x: u32| {
        let b = packed.get(at).copied().unwrap_or(0);
        at += 1;
        (x << 8) | b as u32
    };
    for _ in 0..4 {
        x = read(x);
    }
    let mut out = Vec::new();
    while out.len() < len {
        let mut b = 0u32;
        for _ in 0..8 {
            let mid = lo + ((hi - lo) >> 12) * m.pr as u32;
            let bit = x <= mid;
            if bit { hi = mid } else { lo = mid + 1 }
            m.learn(bit as i32);
            b = b * 2 + bit as u32;
            while (lo ^ hi) & 0xff00_0000 == 0 {
                lo <<= 8;
                hi = (hi << 8) | 255;
                x = read(x);
            }
        }
        out.push(b as u8);
    }
    Some(out)
}

// ---- Letters

const LETTERS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";

pub fn letters(bytes: &[u8]) -> String {
    let mut out = String::new();
    for c in bytes.chunks(3) {
        let n = (c[0] as u32) << 16 | (if c.len() > 1 { c[1] as u32 } else { 0 }) << 8 | if c.len() > 2 { c[2] as u32 } else { 0 };
        for i in 0..=c.len() {
            out.push(LETTERS[(n >> (18 - 6 * i)) as usize & 63] as char);
        }
    }
    out
}

pub fn from_letters(text: &str) -> Option<Vec<u8>> {
    let mut out = Vec::new();
    let (mut n, mut bits) = (0u32, 0);
    for b in text.bytes() {
        let v = LETTERS.iter().position(|l| *l == b)? as u32;
        n = (n << 6 | v) & 0xf_ffff;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push((n >> bits) as u8);
        }
    }
    Some(out)
}

// ---- The check: SHA-256

pub fn sha256(bytes: &[u8]) -> [u8; 32] {
    // The first 32 bits of the fractional parts of the cube roots of the first 64 primes, and of the square roots
    // of the first 8, worked out here instead of copied.
    let mut primes: Vec<u64> = Vec::new();
    let mut n = 2u64;
    while primes.len() < 64 {
        if primes.iter().all(|p| n % p != 0) {
            primes.push(n);
        }
        n += 1;
    }
    let root = |p: u64, cube: bool| -> u32 {
        // The largest r with r^3 <= p 2^96, or r^2 <= p 2^64, by bits; its low 32 bits are the fraction's.
        let mut r: u128 = 0;
        for i in (0..36).rev() {
            let t = r + (1u128 << i);
            let fits = if cube { t * t * t <= (p as u128) << 96 } else { t * t <= (p as u128) << 64 };
            if fits {
                r = t;
            }
        }
        r as u32
    };
    let k: Vec<u32> = primes.iter().map(|p| root(*p, true)).collect();
    let mut h: Vec<u32> = primes[..8].iter().map(|p| root(*p, false)).collect();
    let mut m = bytes.to_vec();
    m.push(0x80);
    while m.len() % 64 != 56 {
        m.push(0);
    }
    m.extend_from_slice(&((bytes.len() as u64) * 8).to_be_bytes());
    for block in m.chunks(64) {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes([block[4 * i], block[4 * i + 1], block[4 * i + 2], block[4 * i + 3]]);
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16].wrapping_add(s0).wrapping_add(w[i - 7]).wrapping_add(s1);
        }
        let mut v = [h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7]];
        for i in 0..64 {
            let s1 = v[4].rotate_right(6) ^ v[4].rotate_right(11) ^ v[4].rotate_right(25);
            let ch = (v[4] & v[5]) ^ (!v[4] & v[6]);
            let t1 = v[7].wrapping_add(s1).wrapping_add(ch).wrapping_add(k[i]).wrapping_add(w[i]);
            let s0 = v[0].rotate_right(2) ^ v[0].rotate_right(13) ^ v[0].rotate_right(22);
            let maj = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]);
            let t2 = s0.wrapping_add(maj);
            v = [t1.wrapping_add(t2), v[0], v[1], v[2], v[3].wrapping_add(t1), v[4], v[5], v[6]];
        }
        for i in 0..8 {
            h[i] = h[i].wrapping_add(v[i]);
        }
    }
    let mut out = [0u8; 32];
    for i in 0..8 {
        out[4 * i..4 * i + 4].copy_from_slice(&h[i].to_be_bytes());
    }
    out
}
