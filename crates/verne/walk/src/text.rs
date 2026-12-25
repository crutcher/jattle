//! A moment of a run as one line of text, and back.
//!
//! There are two lines. The *state* line holds the source and everything the machine holds, so the run goes on from
//! it with no replay. The *moment* line holds the source, a place on the clock and the state's digest: shorter, and
//! whoever reads it runs the program up to there and compares the digest.
//!
//! Two things have no text of their own here, since the source gives them again: the program's syntax, and its
//! lowered code (with a digest of the code, checked). The cache of calls isn't state. Everything else is written.

use base::values::Value;
use eval::eval_ir::{Dest, Frame, Handler, Machine, State, Suspended};
use eval::process::{start_defs, BindingKind, Cell, Gen, Global, Process};
use ir::{Module, Target};
use show::{Show, Text};

use crate::pack::{compress, expand, from_letters, letters, sha256};
use crate::run::{copy_decl, copy_node, Act, Moment, Program, Seen, Walk, NEVER};

const HEAD: &str = "walk1:";
const CHECK: usize = 6;

// ---- Writing

struct Out {
    out: Vec<u8>,
    names: Vec<Vec<u8>>,
}

impl Out {
    fn new() -> Out {
        Out { out: Vec::new(), names: Vec::new() }
    }
    fn n(&mut self, mut n: u64) {
        while n >= 128 {
            self.out.push((n % 128) as u8 + 128);
            n /= 128;
        }
        self.out.push(n as u8);
    }
    fn size(&mut self, n: usize) {
        self.n(n as u64);
    }
    /// A word that is often a small negative number.
    fn word(&mut self, w: u64) {
        self.n((w << 1) ^ if w >> 63 == 1 { u64::MAX } else { 0 });
    }
    fn flag(&mut self, b: bool) {
        self.out.push(b as u8);
    }
    fn bytes(&mut self, b: &[u8]) {
        self.size(b.len());
        self.out.extend_from_slice(b);
    }
    /// A name in full the first time, and by its number after that.
    fn name(&mut self, b: &[u8]) {
        match self.names.iter().position(|n| &n[..] == b) {
            Some(i) => self.size(i + 1),
            None => {
                self.n(0);
                self.bytes(b);
                self.names.push(b.to_vec());
            }
        }
    }
    fn value(&mut self, v: &Value) {
        match v {
            Value::Int(w) => {
                self.out.push(0);
                self.word(*w);
            }
            Value::Float(x) => {
                self.out.push(1);
                self.out.extend_from_slice(&x.to_bits().to_be_bytes());
            }
            Value::Bool(false) => self.out.push(2),
            Value::Bool(true) => self.out.push(3),
            Value::Nothing => self.out.push(4),
            Value::Tuple(xs) => {
                self.out.push(5);
                self.values(xs);
            }
            Value::Range(a, z) => {
                self.out.push(6);
                self.word(*a);
                self.word(*z);
            }
            Value::Function(d, n) => {
                self.out.push(7);
                self.n(*d as u64);
                self.name(n);
            }
            Value::Type(h, n) => {
                self.out.push(8);
                self.n(*h as u64);
                self.name(n);
            }
            Value::Instance(d, n, t) => {
                self.out.push(9);
                self.n(*d as u64);
                self.name(n);
                self.value(t);
            }
            Value::Symbol(x) => {
                self.out.push(10);
                self.name(x);
            }
            Value::Ref(d, c, n) => {
                self.out.push(11);
                self.n(*d as u64);
                self.n(*c as u64);
                self.name(n);
            }
            Value::Str(x) => {
                self.out.push(12);
                self.name(x);
            }
            Value::Char(c) => {
                self.out.push(13);
                self.n(*c as u64);
            }
        }
    }
    fn values(&mut self, xs: &[Value]) {
        self.size(xs.len());
        for x in xs {
            self.value(x);
        }
    }
    fn options(&mut self, xs: &[Option<Value>]) {
        self.size(xs.len());
        for x in xs {
            match x {
                None => self.out.push(14),
                Some(v) => self.value(v),
            }
        }
    }
    fn frame(&mut self, f: &Frame) {
        self.options(&f.slots);
        self.options(&f.values);
        self.size(f.handlers.len());
        for h in &f.handlers {
            self.size(h.target);
            self.n(h.world);
        }
    }
    fn node(&mut self, x: &types::Node) {
        use types::Node::*;
        match x {
            Any => self.out.push(0),
            Bottom => self.out.push(1),
            Nominal(d) => {
                self.out.push(2);
                self.n(*d as u64);
            }
            Union(xs) => {
                self.out.push(3);
                self.handles(xs);
            }
            Tuple(xs) => {
                self.out.push(4);
                self.handles(xs);
            }
            Vararg(xs, t) => {
                self.out.push(5);
                self.handles(xs);
                self.n(*t as u64);
            }
            TypeOf(t) => {
                self.out.push(6);
                self.n(*t as u64);
            }
            TypeEgal(t, k) => {
                self.out.push(7);
                self.n(*t as u64);
                self.n(*k as u64);
            }
        }
    }
    fn handles(&mut self, xs: &[u32]) {
        self.size(xs.len());
        for x in xs {
            self.n(*x as u64);
        }
    }
    fn decl(&mut self, d: &types::Decl) {
        self.name(&d.name);
        for x in [d.sup, d.flags, d.size, d.wrapper, d.name_module] {
            self.n(x as u64);
        }
        self.flag(d.name_init);
        self.size(d.fields.len());
        for f in &d.fields {
            self.name(f);
        }
        self.handles(&d.ftypes);
        self.size(d.params.len());
        for p in &d.params {
            use types::Param::*;
            match p {
                Declared(x) => {
                    self.out.push(0);
                    self.n(*x as u64);
                }
                Ty(x) => {
                    self.out.push(1);
                    self.n(*x as u64);
                }
                IntValue(w) => {
                    self.out.push(2);
                    self.word(*w);
                }
                BoolValue(b) => {
                    self.out.push(3);
                    self.flag(*b);
                }
                SymValue(s) => {
                    self.out.push(4);
                    self.name(s);
                }
            }
        }
    }
    /// A list that starts out as `old`: what is different of it, then what is more. `one` writes one entry.
    fn patch<T>(&mut self, old: &[T], new: &[T], one: impl Fn(&mut Out, &T)) {
        let plain = |x: &T| {
            let mut o = Out::new();
            one(&mut o, x);
            o.out
        };
        let mut changed = Vec::new();
        for i in 0..old.len().min(new.len()) {
            if plain(&old[i]) != plain(&new[i]) {
                changed.push(i);
            }
        }
        self.size(changed.len());
        for i in changed {
            self.size(i);
            one(self, &new[i]);
        }
        self.size(new.len());
        for x in new.iter().skip(old.len()) {
            one(self, x);
        }
    }
    fn process(&mut self, p: &Process) {
        self.size(p.globals.len());
        for g in &p.globals {
            self.name(&g.name);
            match &g.kind {
                BindingKind::Assigned(v) => {
                    self.out.push(0);
                    self.value(v);
                }
                BindingKind::Constant(v) => {
                    self.out.push(1);
                    self.value(v);
                }
                BindingKind::Declared => self.out.push(2),
                BindingKind::Imported => self.out.push(3),
            }
        }
        let first = start_defs();
        self.patch(&first.store, &p.defs.store, |o, x| o.node(x));
        self.patch(&first.decls, &p.defs.decls, |o, x| o.decl(x));
        self.size(p.defs.table.len());
        for e in &p.defs.table {
            self.n(e.sig as u64);
            self.n(e.method as u64);
            self.n(e.min);
            match e.max {
                None => self.n(0),
                Some(w) => self.n(w + 1),
            }
        }
        self.n(p.defs.world);
        self.size(p.heap.len());
        for c in &p.heap {
            self.n(c.decl as u64);
            self.name(&c.name);
            self.values(&c.fields);
        }
        self.n(p.naming.counter);
        self.size(p.naming.reserved.len());
        for n in &p.naming.reserved {
            self.name(n);
        }
        self.values(&p.excs);
    }
    fn state(&mut self, s: &State, fuel: u64) {
        self.process(&s.m.process);
        self.size(s.code);
        self.size(s.pc);
        self.n(fuel - s.fuel);
        self.n(s.m.world);
        self.frame(&s.m.frame);
        self.size(s.callers.len());
        for c in &s.callers {
            self.size(c.code);
            self.size(c.pc);
            self.n(fuel - c.fuel);
            self.n(c.world);
            self.frame(&c.frame);
            match &c.dest {
                Dest::ToSsa(i) => {
                    self.out.push(0);
                    self.size(*i);
                }
                Dest::ToPlace(Target::ToSlot(k)) => {
                    self.out.push(1);
                    self.size(*k);
                }
                Dest::ToPlace(Target::ToGlobal(m, n)) => {
                    self.out.push(match m {
                        Module::Main => 2,
                        Module::Base => 3,
                        Module::Core => 4,
                    });
                    self.name(n);
                }
            }
        }
    }
    /// A place on the clock, as how long before `now` it was.
    fn ago(&mut self, now: u64, c: u64) {
        self.n(if c == NEVER { 0 } else { now - c + 1 });
    }
    fn notes(&mut self, m: &Moment) {
        self.n(m.clock);
        self.n(m.clock - m.moves);
        self.n(m.stops);
        self.out.push(match m.seen {
            Seen::Quiet => 0,
            Seen::Line => 1,
            Seen::Back => 2,
            Seen::End => 3,
        });
        self.flag(m.pending);
        self.ago(m.clock, m.came_from);
        self.ago(m.clock, m.this_stop);
        self.ago(m.clock, m.prev_stop);
        self.ago(m.clock, m.this_line);
        self.ago(m.clock, m.prev_line);
        self.size(m.acts.len());
        for a in &m.acts {
            for c in [a.born, a.last, a.prev, a.carried, a.since] {
                self.ago(m.clock, c);
            }
            self.n(a.mark as u64);
        }
    }
    fn program(&mut self, p: &Program) {
        self.bytes(file_name(&p.shown));
        self.bytes(&p.src);
        self.n(if p.fuel == limits::cli().fuel { 0 } else { p.fuel + 1 });
    }
}

fn file_name(path: &[u8]) -> &[u8] {
    match path.iter().rposition(|b| *b == b'/') {
        Some(i) => &path[i + 1..],
        None => path,
    }
}

// ---- Reading

struct In<'a> {
    b: &'a [u8],
    at: usize,
    names: Vec<Vec<u8>>,
}

impl<'a> In<'a> {
    fn byte(&mut self) -> Option<u8> {
        let b = *self.b.get(self.at)?;
        self.at += 1;
        Some(b)
    }
    fn n(&mut self) -> Option<u64> {
        let mut n = 0u64;
        let mut shift = 0;
        loop {
            let b = self.byte()? as u64;
            if shift > 63 {
                return None;
            }
            n |= (b & 127) << shift;
            shift += 7;
            if b < 128 {
                return Some(n);
            }
        }
    }
    /// A count of things that take a byte each at least, so a broken line can't ask for much room.
    fn size(&mut self) -> Option<usize> {
        let n = self.n()? as usize;
        if n > self.b.len() { None } else { Some(n) }
    }
    fn small(&mut self) -> Option<u32> {
        let n = self.n()?;
        if n >> 32 == 0 { Some(n as u32) } else { None }
    }
    fn word(&mut self) -> Option<u64> {
        let n = self.n()?;
        Some((n >> 1) ^ if n & 1 == 1 { u64::MAX } else { 0 })
    }
    fn flag(&mut self) -> Option<bool> {
        Some(self.byte()? != 0)
    }
    fn bytes(&mut self) -> Option<Vec<u8>> {
        let n = self.size()?;
        let b = self.b.get(self.at..self.at + n)?;
        self.at += n;
        Some(b.to_vec())
    }
    fn name(&mut self) -> Option<Vec<u8>> {
        let i = self.n()? as usize;
        if i == 0 {
            let b = self.bytes()?;
            self.names.push(b.clone());
            Some(b)
        } else {
            self.names.get(i - 1).cloned()
        }
    }
    fn some_value(&mut self) -> Option<Option<Value>> {
        let t = self.byte()?;
        Some(Some(match t {
            0 => Value::Int(self.word()?),
            1 => {
                let mut w = 0u64;
                for _ in 0..8 {
                    w = w << 8 | self.byte()? as u64;
                }
                Value::Float(f64::from_bits(w))
            }
            2 => Value::Bool(false),
            3 => Value::Bool(true),
            4 => Value::Nothing,
            5 => Value::Tuple(self.values()?),
            6 => Value::Range(self.word()?, self.word()?),
            7 => Value::Function(self.small()?, self.name()?),
            8 => Value::Type(self.small()?, self.name()?),
            9 => {
                let d = self.small()?;
                let n = self.name()?;
                Value::Instance(d, Box::new(n), Box::new(self.value()?))
            }
            10 => Value::Symbol(Box::new(self.name()?)),
            11 => {
                let d = self.small()?;
                let c = self.small()?;
                Value::Ref(d, c, Box::new(self.name()?))
            }
            12 => Value::Str(Box::new(self.name()?)),
            13 => Value::Char(self.small()?),
            14 => return Some(None),
            _ => return None,
        }))
    }
    fn value(&mut self) -> Option<Value> {
        self.some_value()?
    }
    fn values(&mut self) -> Option<Vec<Value>> {
        let mut out = Vec::new();
        for _ in 0..self.size()? {
            out.push(self.value()?);
        }
        Some(out)
    }
    fn options(&mut self) -> Option<Vec<Option<Value>>> {
        let mut out = Vec::new();
        for _ in 0..self.size()? {
            out.push(self.some_value()?);
        }
        Some(out)
    }
    fn frame(&mut self) -> Option<Frame> {
        let slots = self.options()?;
        let values = self.options()?;
        let mut handlers = Vec::new();
        for _ in 0..self.size()? {
            handlers.push(Handler { target: self.size()?, world: self.n()? });
        }
        Some(Frame { slots, values, handlers })
    }
    fn handles(&mut self) -> Option<Vec<u32>> {
        let mut out = Vec::new();
        for _ in 0..self.size()? {
            out.push(self.small()?);
        }
        Some(out)
    }
    fn node(&mut self) -> Option<types::Node> {
        use types::Node::*;
        Some(match self.byte()? {
            0 => Any,
            1 => Bottom,
            2 => Nominal(self.small()?),
            3 => Union(self.handles()?),
            4 => Tuple(self.handles()?),
            5 => Vararg(self.handles()?, self.small()?),
            6 => TypeOf(self.small()?),
            7 => TypeEgal(self.small()?, self.small()?),
            _ => return None,
        })
    }
    fn decl(&mut self) -> Option<types::Decl> {
        let name = self.name()?;
        let (sup, flags, size, wrapper, name_module) = (self.small()?, self.small()?, self.small()?, self.small()?, self.small()?);
        let name_init = self.flag()?;
        let mut fields = Vec::new();
        for _ in 0..self.size()? {
            fields.push(self.name()?);
        }
        let ftypes = self.handles()?;
        let mut params = Vec::new();
        for _ in 0..self.size()? {
            use types::Param::*;
            params.push(match self.byte()? {
                0 => Declared(self.small()?),
                1 => Ty(self.small()?),
                2 => IntValue(self.word()?),
                3 => BoolValue(self.flag()?),
                4 => SymValue(self.name()?),
                _ => return None,
            });
        }
        Some(types::Decl { name, sup, flags, size, fields, ftypes, wrapper, params, name_module, name_init })
    }
    fn patch<T>(&mut self, old: Vec<T>, one: impl Fn(&mut In<'a>) -> Option<T>) -> Option<Vec<T>> {
        let mut out = old;
        for _ in 0..self.size()? {
            let i = self.n()? as usize;
            let x = one(self)?;
            *out.get_mut(i)? = x;
        }
        let n = self.n()? as usize;
        out.truncate(n);
        while out.len() < n {
            let x = one(self)?;
            out.push(x);
        }
        Some(out)
    }
    fn process(&mut self) -> Option<Process> {
        let mut globals = Vec::new();
        for _ in 0..self.size()? {
            let name = self.name()?;
            let kind = match self.byte()? {
                0 => BindingKind::Assigned(self.value()?),
                1 => BindingKind::Constant(self.value()?),
                2 => BindingKind::Declared,
                3 => BindingKind::Imported,
                _ => return None,
            };
            globals.push(Global { name, kind });
        }
        let mut defs = start_defs();
        let store = self.patch(defs.store.iter().map(copy_node).collect(), |i| i.node())?;
        let decls = self.patch(defs.decls.iter().map(copy_decl).collect(), |i| i.decl())?;
        defs.store = store;
        defs.decls = decls;
        for _ in 0..self.size()? {
            let (sig, method, min, max) = (self.small()?, self.small()?, self.n()?, self.n()?);
            defs.table.push(dispatch::Entry { sig, method, min, max: if max == 0 { None } else { Some(max - 1) } });
        }
        defs.world = self.n()?;
        let mut heap = Vec::new();
        for _ in 0..self.size()? {
            heap.push(Cell { decl: self.small()?, name: self.name()?, fields: self.values()? });
        }
        let counter = self.n()?;
        let mut reserved = Vec::new();
        for _ in 0..self.size()? {
            reserved.push(self.name()?);
        }
        let excs = self.values()?;
        Some(Process { globals, trace: Vec::new(), defs, bodies: None, heap, naming: Gen { counter, reserved }, excs })
    }
    fn state(&mut self, fuel: u64) -> Option<State> {
        let process = self.process()?;
        let code = self.n()? as usize;
        let pc = self.n()? as usize;
        let left = fuel.checked_sub(self.n()?)?;
        let world = self.n()?;
        let frame = self.frame()?;
        let mut callers = Vec::new();
        for _ in 0..self.size()? {
            let code = self.n()? as usize;
            let pc = self.n()? as usize;
            let left = fuel.checked_sub(self.n()?)?;
            let world = self.n()?;
            let frame = self.frame()?;
            let dest = match self.byte()? {
                0 => Dest::ToSsa(self.n()? as usize),
                1 => Dest::ToPlace(Target::ToSlot(self.n()? as usize)),
                2 => Dest::ToPlace(Target::ToGlobal(Module::Main, self.name()?)),
                3 => Dest::ToPlace(Target::ToGlobal(Module::Base, self.name()?)),
                4 => Dest::ToPlace(Target::ToGlobal(Module::Core, self.name()?)),
                _ => return None,
            };
            callers.push(Suspended { code, pc, fuel: left, frame, world, dest });
        }
        Some(State { code, pc, fuel: left, m: Machine { frame, process, world }, callers })
    }
    fn ago(&mut self, now: u64) -> Option<u64> {
        let n = self.n()?;
        if n == 0 { Some(NEVER) } else { now.checked_sub(n - 1) }
    }
    fn program(&mut self) -> Option<Program> {
        let name = self.bytes()?;
        let src = self.bytes()?;
        let fuel = match self.n()? {
            0 => limits::cli().fuel,
            n => n - 1,
        };
        Some(Program::new(src, name.clone(), name, fuel))
    }
}

// ---- Lines

fn wrap(bytes: &[u8]) -> String {
    let packed = compress(bytes);
    let mut all = sha256(&packed)[..CHECK].to_vec();
    all.extend_from_slice(&packed);
    format!("{HEAD}{}", letters(&all))
}

fn unwrap(line: &str) -> Result<Vec<u8>, String> {
    // A terminal may have broken the line.
    let line: String = line.chars().filter(|c| !c.is_whitespace()).collect();
    let Some(rest) = line.strip_prefix(HEAD) else { return Err(format!("a saved run starts with `{HEAD}`")) };
    let bad = || "that line is damaged: its check doesn't fit".to_string();
    // The last letter may have bits to spare, which have to be 0.
    let all = from_letters(rest).filter(|all| letters(all) == rest).ok_or_else(bad)?;
    if all.len() < CHECK + 1 || sha256(&all[CHECK..])[..CHECK] != all[..CHECK] {
        return Err(bad());
    }
    expand(&all[CHECK..]).ok_or_else(bad)
}

fn digest(b: &[u8]) -> Vec<u8> {
    sha256(b)[..CHECK].to_vec()
}

/// All that a moment is, but for its code and its output.
pub fn moment(w: &Walk) -> (Vec<u8>, Vec<u64>) {
    let m = &w.now;
    let mut n = vec![m.clock, m.moves, m.stops, m.pending as u64, m.this_stop, m.prev_stop, m.this_line, m.prev_line, m.out_len as u64, m.seen as u64, m.ended.is_some() as u64];
    if m.seen == Seen::Back {
        n.push(m.came_from);
    }
    for a in &m.acts {
        n.extend([a.born, a.last, a.prev, a.mark as u64, a.since, a.carried]);
    }
    (w.state_bytes(), n)
}

impl Walk {
    /// Everything the machine holds, as bytes: two moments with the same bytes are the same moment.
    pub fn state_bytes(&self) -> Vec<u8> {
        let mut o = Out::new();
        o.size(self.now.begun);
        o.n(match &self.now.bodies {
            None => 0,
            Some(b) => b.len() as u64 + 1,
        });
        o.state(&self.now.state, self.program.fuel);
        o.out
    }

    /// The text of the code that the run has so far.
    fn code_digest(&self) -> Vec<u8> {
        let mut t = Text::new();
        for l in &self.lowered[..self.now.begun] {
            for s in &l.ci.code {
                s.show(&mut t);
                t.push_byte(10);
            }
        }
        let n = self.now.bodies.as_ref().map_or(0, |b| b.len());
        for b in &self.all_bodies[..n] {
            for s in &b.code {
                s.show(&mut t);
                t.push_byte(10);
            }
        }
        digest(t.bytes())
    }

    /// This moment as a state line. At the run's end the machine holds nothing to go on from, so the line is of
    /// the step before.
    pub fn save(&mut self) -> String {
        // Over before anything ran: the source says it all.
        if self.now.begun == 0 {
            return self.save_short();
        }
        let here = self.now.clock;
        let over = self.now.ended.is_some();
        if over {
            self.go(here - 1);
        }
        let mut o = Out::new();
        o.n(1);
        o.flag(over);
        o.program(&self.program);
        let k = self.now.begun;
        o.size(k);
        let globals = &self.now.state.m.process.globals;
        let holds: Vec<bool> = globals.iter().map(|g| matches!(g.kind, BindingKind::Assigned(_))).collect();
        for l in &self.lowered[..k] {
            // What it was lowered with: the globals there were, and which of them held a value otherwise than now.
            o.size(l.known.len());
            let other: Vec<usize> = (0..l.known.len()).filter(|i| holds.get(*i) != Some(&l.known[*i])).collect();
            o.size(other.len());
            for i in other {
                o.size(i);
            }
            o.n(l.counter);
            o.size(l.reserved);
        }
        o.n(match &self.now.bodies {
            None => 0,
            Some(b) => b.len() as u64 + 1,
        });
        o.notes(&self.now);
        o.state(&self.now.state, self.program.fuel);
        o.size(self.now.out_len);
        for (f, b) in &self.log[..self.now.out_len] {
            o.out.push(*f as u8);
            o.bytes(b);
        }
        o.out.extend_from_slice(&self.code_digest());
        let line = wrap(&o.out);
        if over {
            self.go(here);
        }
        line
    }

    /// This moment as a moment line.
    /// Whether the program, run from its start, comes to this moment, with the same code, lines and output.
    pub fn reached(&self) -> bool {
        Walk::paste(&self.save_short()).map_or(false, |w| {
            let n = self.now.out_len;
            moment(&w) == moment(self) && w.code_digest() == self.code_digest() && w.log[..w.now.out_len] == self.log[..n]
        })
    }

    pub fn save_short(&self) -> String {
        let mut o = Out::new();
        o.n(0);
        o.program(&self.program);
        o.n(self.now.clock);
        o.out.extend_from_slice(&digest(&self.state_bytes()));
        wrap(&o.out)
    }

    /// The run a line of text names, at its moment.
    pub fn paste(line: &str) -> Result<Walk, String> {
        let bytes = unwrap(line)?;
        let bad = || "that line isn't a run that this version can read".to_string();
        let mut i = In { b: &bytes, at: 0, names: Vec::new() };
        match i.n().ok_or_else(bad)? {
            0 => {
                let program = i.program().ok_or_else(bad)?;
                let clock = i.n().ok_or_else(bad)?;
                let want = bytes[i.at..].to_vec();
                let mut w = Walk::new(program);
                w.go(clock);
                if w.now.clock != clock || digest(&w.state_bytes()) != want {
                    return Err("this program doesn't come to that state here: another version of Verne?".to_string());
                }
                Ok(w)
            }
            1 => Walk::paste_state(&mut i).ok_or_else(bad),
            _ => Err(bad()),
        }
    }

    fn paste_state(i: &mut In) -> Option<Walk> {
        let over = i.flag()?;
        let program = i.program()?;
        let fuel = program.fuel;
        // The run's start, so that one can walk back to it.
        let mut w = Walk::new(program);
        let begun = i.size()?;
        let mut with = Vec::new();
        for _ in 0..begun {
            let known = i.size()?;
            let mut other = Vec::new();
            for _ in 0..i.size()? {
                other.push(i.n()? as usize);
            }
            with.push((known, other, i.n()?, i.n()? as usize));
        }
        let bodies = i.n()?;
        let clock = i.n()?;
        let moves = clock.checked_sub(i.n()?)?;
        let stops = i.n()?;
        let seen = match i.byte()? {
            0 => Seen::Quiet,
            1 => Seen::Line,
            2 => Seen::Back,
            _ => return None,
        };
        let pending = i.flag()?;
        let (came_from, this_stop, prev_stop) = (i.ago(clock)?, i.ago(clock)?, i.ago(clock)?);
        let (this_line, prev_line) = (i.ago(clock)?, i.ago(clock)?);
        let mut acts = Vec::new();
        for _ in 0..i.size()? {
            let (born, last, prev, carried, since) = (i.ago(clock)?, i.ago(clock)?, i.ago(clock)?, i.ago(clock)?, i.ago(clock)?);
            acts.push(Act { born, last, prev, carried, since, mark: i.small()? });
        }
        let state = i.state(fuel)?;
        let mut log = Vec::new();
        for _ in 0..i.size()? {
            let f = i.byte()? as u32;
            log.push((f, i.bytes()?));
        }
        // The code again, from the source and what each statement was lowered with.
        let p = &state.m.process;
        for (j, (n, other, counter, reserved)) in with.into_iter().enumerate() {
            if j < w.lowered.len() {
                continue;
            }
            let all = p.globals.get(..n)?;
            let mut held: Vec<bool> = all.iter().map(|g| matches!(g.kind, BindingKind::Assigned(_))).collect();
            for k in other {
                let h = held.get_mut(k)?;
                *h = !*h;
            }
            let others: Vec<Vec<u8>> = all.iter().map(|g| g.name.clone()).collect();
            let known: Vec<Vec<u8>> = all.iter().zip(held.iter()).filter(|(_, h)| **h).map(|(g, _)| g.name.clone()).collect();
            let naming = Gen { counter, reserved: p.naming.reserved.get(..reserved)?.to_vec() };
            let before = w.all_bodies.len();
            let l = w.lower_with(j, &known, &others, &naming, before, held);
            w.lowered.push(l);
        }
        let count = if bodies == 0 { None } else { Some(bodies as usize - 1) };
        let out_len = log.len();
        w.log = log;
        let bodies = match count {
            None => None,
            Some(n) => Some(w.all_bodies.get(..n)?.to_vec()),
        };
        w.now = Moment { state, begun, bodies, clock, moves, stops, seen, acts, pending, came_from, this_stop, prev_stop, this_line, prev_line, out_len, ended: None, stopped_by: 0 };
        if i.b.get(i.at..)? != &w.code_digest()[..] || w.now.acts.len() != w.now.depth() + 1 {
            return None;
        }
        w.keep_here();
        if over {
            w.step();
        }
        Some(w)
    }
}
