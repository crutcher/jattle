//! Which source line each statement of lowered code is from, and which names are in scope there. Lowered code says
//! neither (`ir::Stmt` has no place), so the walker asks lowering itself. It puts a mark before each source
//! statement, a read of a global that the program doesn't name, lowers that, and takes the marks out again. If what
//! is left is the code that really runs, the places of the marks are where its lines start. If not, it uses one line
//! for the whole top-level statement, so a table never speaks of other code.
//!
//! **Scopes.** After a mark it also reads names. Where such a read is a slot's, the name is in scope there, and is
//! that slot. Inside an inner function, reading an outer function's local would capture it and change the code; such
//! reads are found by trying each alone, and left out: the inner function can't see that name.
//!
//! **Where a line ends.** Code after a nested block belongs to the statement around it: in `y = let … end`, the
//! store to `y` does, though the block's last line ran just before. How much code follows a block's last statement
//! is found by lowering once more with `nothing` in that statement's place.

use ast::{copy_expr, fold, spine, Expr, Lit, Span};
use eval::process::Gen;
use ir::{CodeInfo, Module, Operand, Rhs, Stmt};
use lexer::token::Kind;
use lower::run::lower_stmt_warns;
use syntax::tree::Head;

pub struct Mark {
    /// The source statement's first byte, and its line, from 1.
    pub at: usize,
    pub line: usize,
    /// The slots in scope, from 1, each name once; none if it isn't known.
    pub scope: Option<Vec<usize>>,
    /// In an inner function: the names that would be locals of the functions around it. This code doesn't hold them.
    pub hidden: Vec<Vec<u8>>,
}

/// The lines of one `CodeInfo`.
pub struct Table {
    pub marks: Vec<Mark>,
    /// For each statement, from 1: the mark (from 1) of the source statement that starts there, or 0.
    pub starts: Vec<u32>,
    /// And the mark of the innermost source statement that it is part of, or 0.
    pub owner: Vec<u32>,
}

/// How much a table knows, for the tests' counts.
#[derive(Clone, Copy, PartialEq)]
pub enum Quality {
    /// Where each line starts and ends, and the names in scope.
    Full,
    /// Where each line starts; an end or a scope isn't known somewhere.
    Lines,
    /// Only the line of the whole top-level statement.
    Coarse,
}

/// How many times a top-level statement may be lowered again to learn about it, and how many reads one lowering has.
const TRIES: usize = 600;
/// And in all, times the statements of its code, so that a very long function doesn't take a minute.
const WORK: usize = 100_000;
const READS: usize = 400_000;

/// A source statement that gets a mark. The first place is the whole top-level statement, which gets none.
struct Place {
    at: usize,
    /// The statement around it.
    parent: usize,
    /// The next statement of its block.
    next: Option<usize>,
    /// Whether it is the last of a block that isn't a function's body.
    last: bool,
    /// Whether it ends in a jump (`return`, `break`, `continue`).
    jumps: bool,
    closure: bool,
    /// Its scope's number. A name is in scope in all of a block or in none of it, and `if` and `begin` open no scope.
    block: usize,
}

struct Marks<'a> {
    prefix: &'a [u8],
    places: Vec<Place>,
    /// The names to read after place `k`'s mark.
    reads: &'a dyn Fn(usize, bool) -> Vec<Vec<u8>>,
    counts: Vec<usize>,
    /// The place whose statement `nothing` stands for.
    cut: Option<(usize, bool)>,
    around: usize,
    blocks: usize,
    /// The scope around, unless what is walked may open one.
    scope: Option<usize>,
    local: bool,
    closure: bool,
}

pub fn start_of(e: &Expr) -> usize {
    match e {
        Expr::Lit(_, sp) | Expr::Sym(_, sp) | Expr::Head(_, sp) | Expr::Named(_, sp) | Expr::GlobalRef(_, _, sp) => sp.start,
        Expr::Quoted(x) => start_of(x),
        Expr::App(p) => start_of(&p.0),
        Expr::Kw => 0,
    }
}

fn head_of(e: &Expr) -> Option<Head> {
    match e {
        Expr::App(p) => head_of(&p.0),
        Expr::Head(h, _) => Some(*h),
        _ => None,
    }
}

fn is_block(e: &Expr) -> bool {
    matches!(head_of(e), Some(Head::Block))
}

/// `f(x)`, with or without a `where` or a type after it.
fn is_call(e: &Expr) -> bool {
    matches!(head_of(e), Some(Head::Call))
}

const NOWHERE: Span = Span { start: 0, stop: 0 };

impl<'a> Marks<'a> {
    fn new(prefix: &'a [u8], top: usize, reads: &'a dyn Fn(usize, bool) -> Vec<Vec<u8>>, cut: Option<(usize, bool)>) -> Marks<'a> {
        let whole = Place { at: top, parent: 0, next: None, last: false, jumps: false, closure: false, block: 0 };
        Marks { prefix, places: vec![whole], reads, counts: vec![0], cut, around: 0, blocks: 0, scope: None, local: false, closure: false }
    }

    /// A mark and its reads, then the statement `e`.
    fn put(&mut self, e: Expr, at: usize, last: bool, block: usize, out: &mut Vec<Expr>) -> usize {
        let k = self.places.len();
        if self.cut == Some((k, true)) {
            out.push(copy_expr(&e));
        }
        let mut name = self.prefix.to_vec();
        name.extend_from_slice(format!("{k}").as_bytes());
        out.push(Expr::Sym(name, NOWHERE));
        let names = (self.reads)(k, self.closure);
        self.counts.push(names.len());
        for n in names {
            out.push(Expr::Sym(n, NOWHERE));
        }
        let jumps = matches!(head_of(&e), Some(Head::Token(Kind::KwReturn | Kind::KwBreak | Kind::KwContinue)));
        self.places.push(Place { at, parent: self.around, next: None, last, jumps, closure: self.closure, block });
        if self.cut.map_or(false, |(c, _)| c == k) {
            out.push(Expr::Lit(Lit::Nothing, NOWHERE));
        } else {
            let was = self.around;
            self.around = k;
            let e = self.walk(e);
            self.around = was;
            out.push(e);
        }
        k
    }

    fn new_block(&mut self) -> usize {
        self.blocks += 1;
        self.blocks
    }

    /// A block's statements, each after its mark.
    fn block(&mut self, kids: Vec<Expr>, body: bool) -> Vec<Expr> {
        let mut out = Vec::new();
        let n = kids.len();
        let mut before: Option<usize> = None;
        let around = self.scope;
        let block = match around {
            Some(b) => b,
            None => self.new_block(),
        };
        self.scope = Some(block);
        for (i, k) in kids.into_iter().enumerate() {
            if is_block(&k) {
                let k = self.walk(k);
                out.push(k);
                continue;
            }
            let at = start_of(&k);
            let k = self.put(k, at, i + 1 == n && !body, block, &mut out);
            if let Some(b) = before {
                self.places[b].next = Some(k);
            }
            before = Some(k);
        }
        self.scope = around;
        out
    }

    fn all(&mut self, kids: Vec<Expr>, skip: usize) -> Vec<Expr> {
        let mut out = Vec::new();
        for (i, k) in kids.into_iter().enumerate() {
            out.push(if i < skip { k } else { self.walk(k) });
        }
        out
    }

    /// The parts of a scope, whose first part is its head.
    fn within(&mut self, kids: Vec<Expr>, function: bool) -> Vec<Expr> {
        let was = (self.local, self.closure);
        self.closure = self.closure || (function && self.local);
        self.local = true;
        let mut out = Vec::new();
        for (i, k) in kids.into_iter().enumerate() {
            if i == 0 {
                out.push(k);
            } else if function && is_block(&k) {
                let (h, mut ks) = spine(k);
                ks.reverse();
                let mut new = self.block(ks, true);
                new.reverse();
                out.push(fold(h, new));
            } else if function && i == 1 {
                // `f(x) = E` and `x -> E`: a block of one.
                let (at, block) = (start_of(&k), self.new_block());
                let mut inside = Vec::new();
                self.put(k, at, false, block, &mut inside);
                inside.reverse();
                out.push(fold(Expr::Head(Head::Block, NOWHERE), inside));
            } else {
                out.push(self.walk(k));
            }
        }
        (self.local, self.closure) = was;
        out
    }

    fn walk(&mut self, e: Expr) -> Expr {
        let (h, mut kids) = spine(e);
        kids.reverse();
        let scope = self.scope;
        if !matches!(h, Expr::Head(Head::Block | Head::Token(Kind::KwIf | Kind::KwElseif), _)) {
            self.scope = None;
        }
        let mut new = match &h {
            Expr::Head(Head::Block, _) => self.block(kids, false),
            // Its condition runs once a turn, so it has a mark inside.
            Expr::Head(Head::Token(Kind::KwWhile), sp) => {
                let was = self.local;
                self.local = true;
                let mut out = Vec::new();
                for (i, k) in kids.into_iter().enumerate() {
                    if i == 0 {
                        let mut inside = Vec::new();
                        let block = self.new_block();
                        self.put(k, sp.start, true, block, &mut inside);
                        inside.reverse();
                        out.push(fold(Expr::Head(Head::Block, *sp), inside));
                    } else {
                        out.push(self.walk(k));
                    }
                }
                self.local = was;
                out
            }
            Expr::Head(Head::Token(Kind::KwFor | Kind::KwLet), _) => self.within(kids, false),
            Expr::Head(Head::Token(Kind::KwFunction | Kind::Arrow), _) => self.within(kids, true),
            Expr::Head(Head::Token(Kind::Eq), _) if !kids.is_empty() && is_call(&kids[0]) => self.within(kids, true),
            Expr::Head(Head::Token(Kind::KwStruct | Kind::KwAbstract | Kind::KwMacro | Kind::KwQuote), _) => kids,
            _ => self.all(kids, 0),
        };
        self.scope = scope;
        new.reverse();
        fold(h, new)
    }

    fn number(&self, s: &Stmt) -> Option<usize> {
        let Stmt::Atom(Operand::Global(Module::Main, n)) = s else { return None };
        std::str::from_utf8(n.strip_prefix(self.prefix)?).ok()?.parse().ok()
    }
}

fn operand(x: &Operand, new: &[usize]) -> Operand {
    match x {
        Operand::Ssa(i) => Operand::Ssa(new[*i]),
        other => other.clone(),
    }
}

fn operands(xs: &[Operand], new: &[usize]) -> Vec<Operand> {
    xs.iter().map(|x| operand(x, new)).collect()
}

/// A statement whose places are renumbered by `new`.
fn moved(s: &Stmt, new: &[usize]) -> Stmt {
    match s {
        Stmt::Call(xs) => Stmt::Call(operands(xs, new)),
        Stmt::Atom(x) => Stmt::Atom(operand(x, new)),
        Stmt::Assign(t, Rhs::Call(xs)) => Stmt::Assign(t.clone(), Rhs::Call(operands(xs, new))),
        Stmt::Assign(t, Rhs::Atom(x)) => Stmt::Assign(t.clone(), Rhs::Atom(operand(x, new))),
        Stmt::Goto(l) => Stmt::Goto(new[*l]),
        Stmt::GotoIfNot(c, l) => Stmt::GotoIfNot(operand(c, new), new[*l]),
        Stmt::Ret(x) => Stmt::Ret(operand(x, new)),
        Stmt::DefineMethod(f, ts, b) => Stmt::DefineMethod(f.clone(), operands(ts, new), *b),
        Stmt::DeclareType(t, x) => Stmt::DeclareType(t.clone(), operand(x, new)),
        Stmt::DeclareStruct(t, x, m, fs, ts) => Stmt::DeclareStruct(t.clone(), operand(x, new), *m, fs.clone(), operands(ts, new)),
        Stmt::NewStruct(xs) => Stmt::NewStruct(operands(xs, new)),
        Stmt::Enter(l) => Stmt::Enter(new[*l]),
        Stmt::Leave(js) => Stmt::Leave(js.iter().map(|j| new[*j]).collect()),
        Stmt::PopException(j) => Stmt::PopException(new[*j]),
        other => other.clone(),
    }
}

/// A mark found in code: its place, the statement it comes before, and the slot that each read after it was.
struct Found {
    k: usize,
    pc: usize,
    slots: Vec<Option<usize>>,
}

/// Marked code without its marks, and where they were.
fn strip(ci: &CodeInfo, m: &Marks) -> (Vec<Stmt>, Vec<Found>) {
    let n = ci.code.len();
    let mut new = vec![0usize; n + 2];
    let mut kept = 0;
    let mut found = Vec::new();
    let mut keep = Vec::new();
    let mut i = 1;
    while i <= n {
        match m.number(&ci.code[i - 1]) {
            Some(k) if k < m.counts.len() => {
                let mut slots = Vec::new();
                for j in 0..=m.counts[k] {
                    if i + j <= n {
                        new[i + j] = kept + 1;
                        if j > 0 {
                            slots.push(if let Stmt::Atom(Operand::Slot(s)) = &ci.code[i + j - 1] { Some(*s) } else { None });
                        }
                    }
                }
                found.push(Found { k, pc: kept + 1, slots });
                i += 1 + m.counts[k];
            }
            _ => {
                kept += 1;
                new[i] = kept;
                keep.push(i);
                i += 1;
            }
        }
    }
    new[n + 1] = kept + 1;
    (keep.into_iter().map(|i| moved(&ci.code[i - 1], &new)).collect(), found)
}

fn same_code(a: &[Stmt], b: &CodeInfo) -> bool {
    a.len() == b.code.len() && a.iter().zip(b.code.iter()).all(|(x, y)| *x == *y)
}

/// Whether two statements are of one kind, whatever they name.
fn alike(a: &Stmt, b: &Stmt) -> bool {
    std::mem::discriminant(a) == std::mem::discriminant(b)
}

/// Whether a slot's name is one that the source has: lowering's own have a `#`, which a source name can only have
/// inside `var"…"`.
pub fn from_source(name: &[u8], src: &[u8]) -> bool {
    !name.is_empty() && (!name.contains(&b'#') || (name != b"#self#" && has(src, b"var\"") && has(src, name)))
}

fn has(text: &[u8], part: &[u8]) -> bool {
    !part.is_empty() && text.windows(part.len()).any(|w| w == part)
}

/// A name's beginning that no text in `texts` has.
pub fn unused(word: &str, texts: &[&[u8]]) -> Vec<u8> {
    let mut i = 0;
    loop {
        let name = format!("#{word}{i} ").into_bytes();
        if texts.iter().all(|t| !has(t, &name)) {
            return name;
        }
        i += 1;
    }
}

/// How a top-level statement is lowered: as `begin_one` does it, with the globals `known` and `others`, the naming
/// state, and after `before` bodies.
pub struct How<'a> {
    pub src: &'a [u8],
    pub known: &'a [Vec<u8>],
    pub others: &'a [Vec<u8>],
    pub naming: &'a Gen,
    pub before: usize,
}

struct Ask<'a> {
    how: &'a How<'a>,
    e: &'a Expr,
    /// The code that runs: the statement's, then its bodies'.
    real: Vec<&'a CodeInfo>,
    prefix: Vec<u8>,
    tries: usize,
    /// How many it may lower.
    most: usize,
}

impl<'a> Ask<'a> {
    /// The code with marks, stripped, unit by unit; or none if it doesn't lower to as many units.
    fn lower(&mut self, reads: &dyn Fn(usize, bool) -> Vec<Vec<u8>>, cut: Option<(usize, bool)>) -> Option<(Vec<(Vec<Stmt>, Vec<Found>)>, Vec<Place>)> {
        self.tries += 1;
        let prefix = self.prefix.clone();
        let mut m = Marks::new(&prefix, start_of(self.e), reads, cut);
        let marked = m.walk(copy_expr(self.e));
        let h = self.how;
        let (r, bodies, _, _, _) = lower_stmt_warns(h.known, h.others, h.naming, h.before, marked);
        let top = r.ok()?;
        let mut out = vec![strip(&top, &m)];
        out.extend(bodies.iter().map(|b| strip(b, &m)));
        if out.len() != self.real.len() && cut.is_none() { None } else { Some((out, m.places)) }
    }

    fn fits(&self, units: &[(Vec<Stmt>, Vec<Found>)]) -> bool {
        units.iter().zip(self.real.iter()).all(|(u, r)| same_code(&u.0, r))
    }
}

/// The tables of a top-level statement's code and of the bodies it defines, and how much they know.
pub fn tables(how: &How, e: &Expr, ci: &CodeInfo, fresh: &[CodeInfo]) -> (Table, Vec<Table>, Quality) {
    let line = |at: usize| cli::lines::line_at(how.src, at);
    let mut real = vec![ci];
    real.extend(fresh.iter());
    let size: usize = real.iter().map(|c| c.code.len()).sum();
    let most = TRIES.min(WORK / size.max(1)).max(8);
    let mut ask = Ask { how, e, real, prefix: unused("walk", &[how.src]), tries: 0, most };
    let nothing = |_: usize, _: bool| Vec::new();
    let is_struct = matches!(head_of(e), Some(Head::Token(Kind::KwStruct)));

    let first = ask.lower(&nothing, None).filter(|(u, _)| ask.fits(u));
    let Some((units, places)) = first else {
        let mut out: Vec<Table> = ask
            .real
            .iter()
            .enumerate()
            .map(|(j, c)| {
                let at = if j == 0 { Some(start_of(e)) } else { c.site.filter(|_| !is_struct) };
                one_line(c.code.len(), at.map(|at| (at, line(at))), None)
            })
            .collect();
        let rest = out.split_off(1);
        return (out.pop().unwrap(), rest, Quality::Coarse);
    };
    let mut quality = Quality::Full;

    // Which unit each place's mark is in, and where; a mark in code that can't run is in none.
    let mut spot: Vec<Option<(usize, usize)>> = vec![None; places.len()];
    spot[0] = Some((0, 1));
    for (j, (_, found)) in units.iter().enumerate() {
        for f in found {
            spot[f.k] = Some((j, f.pc));
        }
    }

    // ---- Scopes, read at the first statement of each block that can run
    let first: Vec<usize> = (0..places.len())
        .map(|k| (0..=k).find(|i| places[*i].block == places[k].block && spot[*i].is_some()).unwrap_or(k))
        .collect();
    let mut scope: Vec<Option<Vec<usize>>> = (0..places.len()).map(|_| Some(Vec::new())).collect();
    let mut add = |scope: &mut Vec<Option<Vec<usize>>>, units: &[(Vec<Stmt>, Vec<Found>)]| {
        for (_, found) in units {
            for f in found {
                if let Some(s) = &mut scope[f.k] {
                    s.extend(f.slots.iter().flatten().filter(|x| !s.contains(x)).copied().collect::<Vec<usize>>());
                }
            }
        }
    };
    let own = |c: &CodeInfo| {
        let mut names: Vec<Vec<u8>> = Vec::new();
        for n in &c.slotnames {
            if from_source(n, how.src) && !names.contains(n) {
                names.push(n.clone());
            }
        }
        names
    };
    let mut names: Vec<Vec<u8>> = Vec::new();
    for c in &ask.real {
        for n in own(c) {
            if !names.contains(&n) {
                names.push(n);
            }
        }
    }
    let open = (0..places.len()).filter(|k| first[*k] == *k && !places[*k].closure).count();
    let chunk = (READS / open.max(1)).max(1);
    for some in names.chunks(chunk) {
        let reads = |k: usize, closure: bool| if closure || first.get(k) != Some(&k) { Vec::new() } else { some.to_vec() };
        match if ask.tries < ask.most { ask.lower(&reads, None) } else { None } {
            Some((u, _)) if ask.fits(&u) => add(&mut scope, &u),
            _ => {
                quality = Quality::Lines;
                for (k, p) in places.iter().enumerate() {
                    if !p.closure {
                        scope[k] = None;
                    }
                }
                break;
            }
        }
    }
    // Inside inner functions: all of their own names at once, and if that captures one, each alone.
    let inner: Vec<(usize, Vec<Vec<u8>>)> =
        (1..places.len()).filter(|k| places[*k].closure && first[*k] == *k).filter_map(|k| spot[k].map(|(j, _)| (k, own(ask.real[j])))).collect();
    if inner.iter().any(|(_, ns)| !ns.is_empty()) {
        let reads = |k: usize, _: bool| inner.iter().find(|(i, _)| *i == k).map_or(Vec::new(), |(_, ns)| ns.clone());
        match ask.lower(&reads, None) {
            Some((u, _)) if ask.fits(&u) => add(&mut scope, &u),
            _ => {
                for (k, ns) in &inner {
                    for n in ns {
                        if ask.tries >= ask.most {
                            scope[*k] = None;
                            quality = Quality::Lines;
                            break;
                        }
                        let reads = |i: usize, _: bool| if i == *k { vec![n.clone()] } else { Vec::new() };
                        if let Some((u, _)) = ask.lower(&reads, None) {
                            if ask.fits(&u) {
                                add(&mut scope, &u);
                            }
                        }
                    }
                }
            }
        }
    }

    for k in 0..places.len() {
        scope[k] = scope[first[k]].clone();
    }

    // ---- What an inner function can't see
    let mut hidden: Vec<Vec<Vec<u8>>> = vec![Vec::new(); places.len()];
    for k in 1..places.len() {
        let p = places[k].parent;
        let (Some((j, _)), Some((i, _))) = (spot[k], spot[p]) else { continue };
        if first[k] != k {
            hidden[k] = hidden[first[k]].clone();
            continue;
        }
        let mut names = hidden[p].clone();
        if i != j {
            names.extend(scope[p].iter().flatten().map(|s| ask.real[i].slotnames[*s - 1].clone()));
        }
        let mine = &ask.real[j].slotnames;
        names.retain(|n| from_source(n, how.src) && !scope[k].iter().flatten().any(|s| mine[*s - 1] == *n));
        if has(how.src, b"global") {
            // `global x` in the inner function: then reading it there takes nothing from around.
            names.retain(|n| {
                let reads = |at: usize, _: bool| if at == k { vec![n.clone()] } else { Vec::new() };
                ask.tries >= ask.most || !ask.lower(&reads, None).map_or(false, |(u, _)| ask.fits(&u))
            });
        }
        hidden[k] = names;
    }

    // ---- Where each statement's code ends, as the place after it
    let mut end: Vec<usize> = vec![0; places.len()];
    end[0] = ci.code.len() + 1;
    for k in 1..places.len() {
        let Some((j, pc)) = spot[k] else { continue };
        let code = &ask.real[j].code;
        let around = match spot[places[k].parent] {
            Some((i, _)) if i == j && places[k].parent != 0 || i == j && j == 0 => end[places[k].parent],
            _ => code.len() + 1,
        };
        end[k] = around;
        let next = places[k].next.and_then(|n| spot[n]);
        if let Some((i, at)) = next {
            if i == j {
                end[k] = at;
            }
        } else if places[k].jumps {
            let jump = (pc..=code.len()).find(|i| matches!(code[*i - 1], Stmt::Goto(_) | Stmt::Ret(_)));
            end[k] = jump.map_or(around, |i| i + 1).min(around);
        } else if places[k].last {
            let mut known = false;
            // `nothing` after the statement, which keeps the names that it assigns; or, if nothing gets past it, in its place.
            for keep in [true, false] {
                if known || ask.tries >= ask.most {
                    break;
                }
                let Some((u, _)) = ask.lower(&nothing, Some((k, keep))) else { continue };
                // An inner function in a statement cut out is a body less, so its unit may have another number.
                if let Some((c, f)) = u.iter().find_map(|(c, found)| found.iter().find(|f| f.k == k).map(|f| (c, f))) {
                    let tail = &c[f.pc - 1..];
                    if tail.len() <= code.len() && code.len() - tail.len() + 1 >= pc && tail.iter().zip(code[code.len() - tail.len()..].iter()).all(|(a, b)| alike(a, b)) {
                        end[k] = (code.len() - tail.len() + 1).min(around);
                        known = true;
                    }
                }
            }
            if !known {
                quality = Quality::Lines;
            }
        }
    }

    // ---- The tables
    let mut out = Vec::new();
    for j in 0..ask.real.len() {
        let n = ask.real[j].code.len();
        let mine: Vec<usize> = (0..places.len()).filter(|k| spot[*k].map_or(false, |(i, _)| i == j)).collect();
        if mine.is_empty() {
            // A method that fills in default arguments has only its definition's line. A struct's constructors have
            // none that a person wrote.
            let at = ask.real[j].site.filter(|_| !is_struct);
            let all: Vec<usize> = (1..=ask.real[j].slotnames.len()).filter(|s| from_source(&ask.real[j].slotnames[*s - 1], how.src)).collect();
            let mut table = one_line(n, at.map(|at| (at, line(at))), Some(all));
            // Which function it is inside of isn't known, if any.
            if places.iter().any(|p| p.closure) {
                for m in &mut table.marks {
                    m.hidden = names.iter().filter(|x| !ask.real[j].slotnames.contains(x)).cloned().collect();
                }
            }
            out.push(table);
            continue;
        }
        let mut starts = vec![0u32; n + 2];
        let mut owner = vec![0u32; n + 2];
        let mut marks = Vec::new();
        for k in mine {
            let (_, pc) = spot[k].unwrap();
            marks.push(Mark { at: places[k].at, line: line(places[k].at), scope: scope[k].take(), hidden: std::mem::take(&mut hidden[k]) });
            let m = marks.len() as u32;
            starts[pc] = m;
            for i in pc..end[k].min(n + 1) {
                owner[i] = m;
            }
        }
        // What comes before the first line is part of it.
        for i in 1..=n {
            if owner[i] == 0 {
                owner[i] = 1;
            }
        }
        out.push(Table { marks, starts, owner });
    }
    let rest = out.split_off(1);
    (out.pop().unwrap(), rest, quality)
}

/// A table that has one line, or none.
fn one_line(n: usize, at: Option<(usize, usize)>, scope: Option<Vec<usize>>) -> Table {
    match at {
        Some((at, line)) => {
            let mut starts = vec![0u32; n + 2];
            starts[1] = 1;
            Table { marks: vec![Mark { at, line, scope, hidden: Vec::new() }], starts, owner: vec![1; n + 2] }
        }
        None => Table { marks: Vec::new(), starts: vec![0; n + 2], owner: vec![0; n + 2] },
    }
}

/// Whether a top-level statement only defines something, so that a walk needn't stop at it.
pub fn defines(e: &Expr) -> bool {
    let (h, kids) = spine(copy_expr(e));
    match h {
        Expr::Head(Head::Token(Kind::KwFunction | Kind::KwStruct | Kind::KwAbstract), _) => true,
        // `f(x) = …`, whose left side is a call. The kids are the latest first.
        Expr::Head(Head::Token(Kind::Eq), _) => kids.last().map_or(false, is_call),
        _ => false,
    }
}
