//! Which source line each statement of lowered code is from. Lowered code doesn't say (`ir::Stmt` has no place),
//! so the walker asks lowering itself: it puts a mark before each source statement, a read of a global that no
//! program can name, lowers that, and takes the marks out again. If what is left is the code that really runs, the
//! places of the marks are its lines. If not, it uses a coarser table, so a table never speaks of other code.
//!
//! After each mark it also reads every local's name. Where that read is a slot's, the name is in scope there.

use ast::{copy_expr, fold, spine, Expr, Span};
use eval::process::Gen;
use ir::{CodeInfo, Module, Operand, Rhs, Stmt};
use lexer::token::Kind;
use lower::run::lower_stmt_warns;
use syntax::tree::Head;

pub struct Mark {
    /// The source statement's first byte, and its line, from 1.
    pub at: usize,
    pub line: usize,
    /// The slots in scope, from 1, in the order of their names' first use; none if it isn't known.
    pub scope: Option<Vec<usize>>,
}

/// The lines of one `CodeInfo`.
pub struct Table {
    pub marks: Vec<Mark>,
    /// For each statement, from 1: the mark (from 1) of the source statement that starts there, or 0.
    pub starts: Vec<u32>,
}

/// How much a table knows, for the tests' counts.
#[derive(Clone, Copy, PartialEq)]
pub enum Quality {
    /// Lines, and names in scope.
    Full,
    /// Lines alone.
    Lines,
    /// Only the line of the whole top-level statement.
    Coarse,
}

const NAME: &[u8] = b"#walk ";

struct Marks {
    /// The names read after each mark.
    names: Vec<Vec<u8>>,
    /// Each mark's place, and how many names are read after it.
    places: Vec<(usize, usize)>,
    /// Whether this is inside a scope with locals; and inside a closure there, where reading an outer local would
    /// capture it and change the code, so that no names are read.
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

fn is_block(e: &Expr) -> bool {
    match e {
        Expr::App(p) => is_block(&p.0),
        Expr::Head(Head::Block, _) => true,
        _ => false,
    }
}

/// `f(x)`, with or without a `where` or a type after it.
fn is_call(e: &Expr) -> bool {
    match e {
        Expr::App(p) => is_call(&p.0),
        Expr::Head(Head::Call, _) => true,
        _ => false,
    }
}

const NOWHERE: Span = Span { start: 0, stop: 0 };

impl Marks {
    /// A mark's reads, before the statement that starts at `at`.
    fn put(&mut self, at: usize, out: &mut Vec<Expr>) {
        let mut name = NAME.to_vec();
        name.extend_from_slice(format!("{}", self.places.len()).as_bytes());
        out.push(Expr::Sym(name, NOWHERE));
        let names: &[Vec<u8>] = if self.closure { &[] } else { &self.names };
        self.places.push((at, names.len()));
        for n in names {
            out.push(Expr::Sym(n.clone(), NOWHERE));
        }
    }

    /// The parts of a function or of a scope, whose first part is its head.
    fn within(&mut self, kids: Vec<Expr>, function: bool) -> Vec<Expr> {
        let was = (self.local, self.closure);
        self.closure = self.closure || (function && self.local);
        self.local = true;
        let out = self.all(kids, 1);
        (self.local, self.closure) = was;
        out
    }

    fn all(&mut self, kids: Vec<Expr>, skip: usize) -> Vec<Expr> {
        let mut out = Vec::new();
        for (i, k) in kids.into_iter().enumerate() {
            out.push(if i < skip { k } else { self.walk(k) });
        }
        out
    }

    fn walk(&mut self, e: Expr) -> Expr {
        let (h, mut kids) = spine(e);
        kids.reverse();
        let mut new = match &h {
            Expr::Head(Head::Block, _) => {
                let mut out = Vec::new();
                for k in kids {
                    if !is_block(&k) {
                        self.put(start_of(&k), &mut out);
                    }
                    out.push(self.walk(k));
                }
                out
            }
            // Its condition runs once a turn, so its mark goes inside.
            Expr::Head(Head::Token(Kind::KwWhile), sp) => {
                let was = self.local;
                self.local = true;
                let mut out = Vec::new();
                for (i, k) in kids.into_iter().enumerate() {
                    if i == 0 {
                        let mut inside = Vec::new();
                        self.put(sp.start, &mut inside);
                        inside.push(self.walk(k));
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
        new.reverse();
        fold(h, new)
    }
}

fn mark_name(s: &Stmt) -> Option<usize> {
    let Stmt::Atom(Operand::Global(Module::Main, n)) = s else { return None };
    if n.len() <= NAME.len() || &n[..NAME.len()] != NAME {
        return None;
    }
    let mut k = 0;
    for b in &n[NAME.len()..] {
        k = k * 10 + (*b - 48) as usize;
    }
    Some(k)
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

/// Marked code without its marks, and its table.
fn strip(ci: &CodeInfo, m: &Marks, src: &[u8]) -> (Vec<Stmt>, Table) {
    let n = ci.code.len();
    let mut new = vec![0usize; n + 2];
    let mut kept = 0;
    let mut found: Vec<(usize, usize, Vec<usize>)> = Vec::new();
    let mut i = 1;
    while i <= n {
        if let Some(k) = mark_name(&ci.code[i - 1]) {
            let mut scope = Vec::new();
            let reads = m.places[k].1;
            for j in 0..=reads {
                if i + j <= n {
                    new[i + j] = kept + 1;
                    if let Stmt::Atom(Operand::Slot(s)) = &ci.code[i + j - 1] {
                        scope.push(*s);
                    }
                }
            }
            found.push((kept + 1, k, scope));
            i += 1 + reads;
        } else {
            kept += 1;
            new[i] = kept;
            i += 1;
        }
    }
    new[n + 1] = kept + 1;
    let mut code = Vec::new();
    let mut i = 1;
    while i <= n {
        if let Some(k) = mark_name(&ci.code[i - 1]) {
            i += 1 + m.places[k].1;
        } else {
            code.push(moved(&ci.code[i - 1], &new));
            i += 1;
        }
    }
    let mut starts = vec![0u32; kept + 2];
    let mut marks = Vec::new();
    for (pc, k, scope) in found {
        let (at, reads) = m.places[k];
        marks.push(Mark { at, line: cli::lines::line_at(src, at), scope: if reads == 0 { None } else { Some(scope) } });
        starts[pc] = marks.len() as u32;
    }
    (code, Table { marks, starts })
}

fn same_code(a: &[Stmt], b: &CodeInfo) -> bool {
    a.len() == b.code.len() && a.iter().zip(b.code.iter()).all(|(x, y)| *x == *y)
}

/// Whether a slot's name is one that the source has.
pub fn from_source(name: &[u8]) -> bool {
    !name.is_empty() && !name.contains(&b'#')
}

/// The tables of a top-level statement's code and of the bodies it defines, and how much they know. `e` is lowered
/// as `begin_one` lowers it: with the globals `known` and `others`, the naming state `g`, after `k` bodies.
pub fn tables(src: &[u8], e: &Expr, known: &[Vec<u8>], others: &[Vec<u8>], g: &Gen, k: usize, ci: &CodeInfo, fresh: &[CodeInfo]) -> (Table, Vec<Table>, Quality) {
    let mut names: Vec<Vec<u8>> = Vec::new();
    for c in std::iter::once(ci).chain(fresh.iter()) {
        for n in &c.slotnames {
            if from_source(n) && !names.contains(n) {
                names.push(n.clone());
            }
        }
    }
    let top = start_of(e);
    let top_line = cli::lines::line_at(src, top);
    for quality in [Quality::Full, Quality::Lines] {
        // Reading 300 names at every mark costs more than it tells.
        if quality == Quality::Full && names.len() > 300 {
            continue;
        }
        let mut m = Marks { names: if quality == Quality::Full { names.clone() } else { Vec::new() }, places: Vec::new(), local: false, closure: false };
        let marked = m.walk(copy_expr(e));
        let (r, bodies, _, _, _) = lower_stmt_warns(known, others, g, k, marked);
        let Ok(mci) = r else { continue };
        let (code, mut table) = strip(&mci, &m, src);
        if !same_code(&code, ci) || bodies.len() != fresh.len() {
            continue;
        }
        let mut out = Vec::new();
        let mut fine = true;
        for (b, real) in bodies.iter().zip(fresh.iter()) {
            let (code, t) = strip(b, &m, src);
            fine = fine && same_code(&code, real);
            out.push(t);
        }
        if fine {
            // The statement itself starts at 1, whatever starts inside it there.
            if table.starts.len() > 1 && table.starts[1] == 0 {
                table.marks.push(Mark { at: top, line: top_line, scope: Some(Vec::new()) });
                table.starts[1] = table.marks.len() as u32;
            }
            return (table, out, quality);
        }
    }
    let coarse = |n: usize, at: usize| {
        let mut starts = vec![0u32; n + 2];
        starts[1] = 1;
        Table { marks: vec![Mark { at, line: cli::lines::line_at(src, at), scope: None }], starts }
    };
    // A body's own place, where it has one; a struct's constructors have none, and no line.
    let bodies = fresh
        .iter()
        .map(|b| match b.site {
            Some(at) => coarse(b.code.len(), at),
            None => Table { marks: Vec::new(), starts: vec![0; b.code.len() + 2] },
        })
        .collect();
    (coarse(ci.code.len(), top), bodies, Quality::Coarse)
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
