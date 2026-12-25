//! Reading a moment: the names in scope, their values, and what an expression gives there. Nothing here changes
//! the run: an expression runs on a copy.

use ast::{spine, Expr};
use base::values::{Outcome, Value};
use eval::eval_ir::{entry, room, s_run, start_state, uncaught, Frame, Run};
use eval::process::{BindingKind, Cell, Global, Process};
use lower::run::{begin_one, Begun};
use syntax::validate::parse_validated;

use crate::lines::{from_source, unused};
use crate::run::{copy_process, Walk};

/// A name in a call, and its slot.
pub struct Local {
    pub name: Vec<u8>,
    pub slot: usize,
    pub value: Option<Value>,
}

/// What a watch looks at.
pub enum Watch {
    /// A slot of the activation born at a clock.
    Slot(u64, usize),
    Global(Vec<u8>),
    /// A field of an object: its place on the heap, and the field, from 0.
    Field(usize, usize),
}

/// The object an instance is, for people: they count from 1.
pub fn object(cell: u32) -> usize {
    cell as usize + 1
}

/// Writes `v`, and stops soon after `most` bytes: values share their parts, so a small state can hold a value whose
/// text has no end that one could wait for.
fn inside(v: &Value, heap: &[Cell], depth: usize, most: usize, out: &mut Vec<u8>) {
    if out.len() > most {
        return;
    }
    match v {
        Value::Tuple(xs) => {
            out.push(b'(');
            for (i, x) in xs.iter().enumerate() {
                if out.len() > most {
                    break;
                }
                if i > 0 {
                    out.extend_from_slice(b", ");
                }
                inside(x, heap, depth, most, out);
            }
            if xs.len() == 1 {
                out.push(b',');
            }
            out.push(b')');
        }
        Value::Instance(d, n, t) => match &**t {
            Value::Tuple(xs) if *d as u64 != eval::builtins::INTRINSIC_DECL => {
                out.extend_from_slice(n);
                fields(xs, heap, depth, most, out);
            }
            _ => eval::builtins::show_value(out, v),
        },
        Value::Ref(_, c, n) => {
            out.extend_from_slice(n);
            match heap.get(*c as usize) {
                Some(cell) if depth > 0 => fields(&cell.fields, heap, depth - 1, most, out),
                _ => out.extend_from_slice(b"(...)"),
            }
        }
        _ => eval::builtins::show_value(out, v),
    }
}

fn fields(xs: &[Value], heap: &[Cell], depth: usize, most: usize, out: &mut Vec<u8>) {
    out.push(b'(');
    for (i, x) in xs.iter().enumerate() {
        if out.len() > most {
            break;
        }
        if i > 0 {
            out.extend_from_slice(b", ");
        }
        if let Value::Ref(_, c, _) = x {
            inside(x, heap, depth, most, out);
            out.extend_from_slice(format!(" #{}", object(*c)).as_bytes());
        } else {
            inside(x, heap, depth, most, out);
        }
    }
    out.push(b')');
}

/// A value as text, for a list. A mutable instance is shown with its fields as they are now.
pub fn show(v: &Value, heap: &[Cell]) -> String {
    shown(v, heap, 1000)
}

/// The same for the one value that was asked for.
pub fn show_all(v: &Value, heap: &[Cell]) -> String {
    shown(v, heap, 20_000)
}

fn shown(v: &Value, heap: &[Cell], most: usize) -> String {
    let mut out = Vec::new();
    inside(v, heap, 3, most, &mut out);
    if out.len() > most {
        out.truncate(most);
        return format!("{} ... (cut here: too long to show)", String::from_utf8_lossy(&out).trim_end_matches('\u{fffd}'));
    }
    text(&out)
}

pub fn text(b: &[u8]) -> String {
    String::from_utf8_lossy(b).into_owned()
}

fn held(k: &BindingKind) -> Option<&Value> {
    match k {
        BindingKind::Assigned(v) | BindingKind::Constant(v) => Some(v),
        _ => None,
    }
}

pub fn same(a: Option<&Value>, b: Option<&Value>) -> bool {
    match (a, b) {
        (None, None) => true,
        (Some(x), Some(y)) => *x == *y,
        _ => false,
    }
}

impl Walk {
    pub fn heap(&self) -> &[Cell] {
        &self.now.state.m.process.heap
    }

    /// Activation `i`'s code and frame; the outermost is 0.
    pub fn frame(&self, i: usize) -> Option<(usize, &Frame)> {
        let s = &self.now.state;
        if i < s.callers.len() {
            Some((s.callers[i].code, &s.callers[i].frame))
        } else if i == s.callers.len() && self.now.ended.is_none() {
            Some((s.code, &s.m.frame))
        } else {
            None
        }
    }

    /// The line activation `i` is on, if it has one.
    pub fn line(&self, i: usize) -> Option<usize> {
        let (code, _) = self.frame(i)?;
        let m = self.now.acts[i].mark as usize;
        let t = self.table(code);
        if m == 0 || m > t.marks.len() { None } else { Some(t.marks[m - 1].line) }
    }

    /// The function activation `i` runs, or none at the top.
    pub fn function(&self, i: usize) -> Option<Vec<u8>> {
        let (code, f) = self.frame(i)?;
        if code == 0 {
            return None;
        }
        match f.slots.first() {
            Some(Some(Value::Function(_, n))) if !n.contains(&b'#') => Some(n.clone()),
            Some(Some(Value::Type(_, n))) => Some(n.clone()),
            // A closure: an instance of a type of its own, whose name nobody wrote.
            _ => Some(b"an anonymous function".to_vec()),
        }
    }

    /// The arguments of activation `i`, as they are now, whatever hides them.
    pub fn arguments(&self, i: usize) -> Vec<(String, Value)> {
        let Some((code, f)) = self.frame(i) else { return Vec::new() };
        if code == 0 {
            return Vec::new();
        }
        let ci = self.code(code);
        (2..=ci.nargs)
            .filter(|k| from_source(&ci.slotnames[*k - 1], &self.program.src))
            .filter_map(|k| f.slots.get(k - 1).cloned().flatten().map(|v| (text(&ci.slotnames[k - 1]), v)))
            .collect()
    }

    /// The names in scope in activation `i`, each once, with their values. A name without a value yet has none.
    pub fn locals(&self, i: usize) -> Vec<Local> {
        if i < self.now.acts.len() { self.locals_at(i, self.now.acts[i].mark) } else { Vec::new() }
    }

    /// Whether activation `i` is at a line whose scope the tables don't know.
    pub fn scope_unknown(&self, i: usize) -> bool {
        let Some((code, _)) = self.frame(i) else { return false };
        let m = self.now.acts[i].mark as usize;
        let t = self.table(code);
        m > 0 && m <= t.marks.len() && t.marks[m - 1].scope.is_none()
    }

    /// The names in scope at line `mark` of activation `i`.
    pub fn locals_at(&self, i: usize, mark: u32) -> Vec<Local> {
        let mut out: Vec<Local> = Vec::new();
        let Some((code, f)) = self.frame(i) else { return out };
        let ci = self.code(code);
        let m = mark as usize;
        let t = self.table(code);
        let known = if m > 0 && m <= t.marks.len() { t.marks[m - 1].scope.as_ref() } else { None };
        // With no known scope, only the names that the code has once: of the others, nobody can say which is meant.
        let slots: Vec<usize> = match known {
            Some(s) => s.clone(),
            None => (1..=ci.slotnames.len()).filter(|k| ci.slotnames.iter().filter(|n| **n == ci.slotnames[*k - 1]).count() == 1).collect(),
        };
        for k in slots {
            if k == 0 || k > ci.slotnames.len() || !from_source(&ci.slotnames[k - 1], &self.program.src) {
                continue;
            }
            let name = ci.slotnames[k - 1].clone();
            let value = f.slots.get(k - 1).cloned().flatten();
            out.push(Local { name, slot: k, value });
        }
        out
    }

    /// Why `n` can't be read at line `mark` of activation `i`, if it can't: there it would be a local of the function
    /// around this one, whose value this one doesn't hold.
    fn out_of_reach(&self, i: usize, mark: u32, n: &[u8]) -> Option<String> {
        let (code, _) = self.frame(i)?;
        let m = self.table(code).marks.get((mark as usize).checked_sub(1)?)?;
        if m.hidden.iter().any(|h| h == n) {
            Some(format!("`{}` belongs to the function around this one. This one doesn't use it, so its value isn't known here: try `back out`", text(n)))
        } else {
            None
        }
    }

    pub fn globals(&self) -> &[Global] {
        &self.now.state.m.process.globals
    }

    /// The globals that hold data, and not a function or a type.
    pub fn data(&self) -> Vec<(&[u8], &Value)> {
        self.globals()
            .iter()
            .filter(|g| from_source(&g.name, &self.program.src))
            .filter_map(|g| held(&g.kind).map(|v| (&g.name[..], v)))
            .filter(|(_, v)| !matches!(v, Value::Function(_, _) | Value::Type(_, _)))
            .collect()
    }

    // ---- Watches

    /// Whether what a watch looks at is there: a call's name is, as long as the call.
    pub fn there(&self, w: &Watch) -> bool {
        match w {
            Watch::Slot(born, _) => self.now.ended.is_none() && self.now.acts.iter().any(|a| a.born == *born),
            _ => true,
        }
    }

    /// What a watch sees now: none if it isn't there, or has no value.
    pub fn seen(&self, w: &Watch) -> Option<&Value> {
        match w {
            Watch::Slot(born, k) => {
                let i = self.now.acts.iter().position(|a| a.born == *born)?;
                let (_, f) = self.frame(i)?;
                f.slots.get(*k - 1)?.as_ref()
            }
            Watch::Global(n) => self.globals().iter().find(|g| g.name == *n).and_then(|g| held(&g.kind)),
            Watch::Field(c, k) => self.heap().get(*c)?.fields.get(*k),
        }
    }

    /// The watch for a path, `x` or `x.f.g`, as its names stand here; or why there is none. What is inside an
    /// immutable value changes only with the variable or field that holds the value, so that is watched, and named.
    pub fn watch(&self, path: &str) -> Result<(Watch, String), String> {
        let mut parts = path.split('.');
        let first = parts.next().unwrap().trim();
        let i = self.now.acts.len() - 1;
        let mut w = match self.locals(i).into_iter().find(|l| l.name == first.as_bytes()) {
            Some(l) => Watch::Slot(self.now.acts[i].born, l.slot),
            None if self.out_of_reach(i, self.now.acts[i].mark, first.as_bytes()).is_some() => {
                return Err(self.out_of_reach(i, self.now.acts[i].mark, first.as_bytes()).unwrap());
            }
            None => match self.globals().iter().find(|g| g.name == first.as_bytes()) {
                Some(_) => Watch::Global(first.as_bytes().to_vec()),
                None => return Err(format!("there is no `{first}` here")),
            },
        };
        let mut watched = first.to_string();
        let mut read = first.to_string();
        let mut now = self.seen(&w).cloned();
        for f in parts {
            let f = f.trim();
            read = format!("{read}.{f}");
            let (d, n) = match &now {
                Some(Value::Ref(d, _, n)) | Some(Value::Instance(d, n, _)) => (*d, text(n)),
                Some(_) => return Err(format!("what is before `.{f}` has no fields")),
                None => return Err(format!("nothing before `.{f}` has a value here")),
            };
            let Some(k) = self.now.state.m.process.defs.decls.get(d as usize).and_then(|d| d.fields.iter().position(|x| x == f.as_bytes())) else {
                return Err(format!("a {n} has no field `{f}`"));
            };
            now = match &now {
                Some(Value::Ref(_, c, _)) => {
                    w = Watch::Field(*c as usize, k);
                    watched = read.clone();
                    self.seen(&w).cloned()
                }
                Some(Value::Instance(_, _, t)) => match &**t {
                    Value::Tuple(xs) => xs.get(k).cloned(),
                    _ => None,
                },
                _ => None,
            };
        }
        Ok((w, watched))
    }

    /// The step that last changed what `w` sees, before now: the clock after it. It looks from the latest kept
    /// state on, then from the one before, and so on, so a late change is found fast.
    pub fn last_change(&mut self, w: &Watch) -> Option<(u64, Option<Value>, Option<Value>)> {
        let here = self.now.clock;
        let clocks: Vec<u64> = self.kept_clocks().into_iter().filter(|c| *c < here).collect();
        let mut end = here;
        for i in (0..clocks.len()).rev() {
            self.take_up(i);
            let mut was = self.seen(w).cloned();
            let mut found = None;
            while self.now.clock < end {
                self.step();
                if self.there(w) && !same(self.seen(w), was.as_ref()) {
                    let new = self.seen(w).cloned();
                    found = Some((self.now.clock, was, new.clone()));
                    was = new;
                }
            }
            if found.is_some() {
                self.go(here);
                return found;
            }
            end = clocks[i];
        }
        self.go(here);
        None
    }

    // ---- Expressions

    /// What `src` gives here, as text: Verne's own evaluator runs it on a copy, with this call's names. What it
    /// prints comes first. The run goes on as if nobody had asked.
    pub fn ask(&self, src: &str) -> Result<(Value, Process, Vec<u8>), String> {
        self.ask_at(src, self.now.act().mark)
    }

    /// The same with the names of line `mark` of this call.
    pub fn ask_at(&self, src: &str, mark: u32) -> Result<(Value, Process, Vec<u8>), String> {
        let (nodes, found) = parse_validated(limits::cli().parse_depth, src.as_bytes());
        if found.iter().any(|d| !d.warning) {
            return Err(NOT_JULIA.to_string());
        }
        let Some(top) = ast::to_expr(src.as_bytes(), &nodes) else { return Err(NOT_JULIA.to_string()) };
        let (_, mut kids) = spine(top);
        if kids.len() != 1 {
            return Err(NOT_ONE.to_string());
        }
        for n in words(src) {
            if let Some(why) = self.out_of_reach(self.now.acts.len() - 1, mark, &n) {
                return Err(why);
            }
        }
        let mut p = copy_process(&self.now.state.m.process);
        p.bodies = self.now.bodies.clone().or(p.bodies);
        let mut names = Vec::new();
        // The call's own names become globals of the copy, under names that neither the program nor `src` has.
        let mine = unused("local", &[&self.program.src, src.as_bytes()]);
        for l in self.locals_at(self.now.acts.len() - 1, mark) {
            if let Some(v) = l.value {
                p.globals.push(Global { name: joined(&mine, &l.name), kind: BindingKind::Assigned(v) });
            }
            // A name with no value yet hides a global all the same.
            names.push(l.name);
        }
        let e = with_names(kids.pop().unwrap(), &names, &mine);
        match begin_one(e, p) {
            Begun::Stops(_, _) => Err("that doesn't lower".to_string()),
            Begun::Runs(ci, bodies, p1) => {
                let mut s = start_state(ASK_FUEL, entry(&ci, p1));
                let r = s_run(room(), &ci, &bodies, &mut s);
                let mut p2 = s.m.process;
                let mut out = Vec::new();
                eval::process::stdout_of(&p2.trace, &mut out);
                match r {
                    Run::Finished(Outcome::Ok(v)) => Ok((v, p2, out)),
                    Run::Finished(Outcome::Thrown(x)) => {
                        let x = uncaught(x, &mut p2, &bodies);
                        let mut why = Vec::new();
                        cli::render_uncaught(&x, &mut why);
                        let why = text(&why);
                        let mine = text(&mine);
                        Err(if why.contains(&mine) { why.replace(&mine, "").replace("not defined in `Main`", "not defined in local scope") } else { why })
                    }
                    Run::OutOfFuel => Err("it ran too long".to_string()),
                }
            }
        }
    }

    /// Whether `src` is true with the names of line `mark`: none if it has no value there, or isn't a `Bool`.
    pub fn truth(&self, src: &str, mark: u32) -> Option<bool> {
        match self.ask_at(src, mark) {
            Ok((Value::Bool(b), _, _)) => Some(b),
            _ => None,
        }
    }
}

pub const NOT_JULIA: &str = "that isn't Julia";
pub const NOT_ONE: &str = "give one expression";

/// The names that an expression has in it.
pub fn words(src: &str) -> Vec<Vec<u8>> {
    fn go(e: &Expr, out: &mut Vec<Vec<u8>>) {
        match e {
            Expr::Sym(n, _) => out.push(n.clone()),
            Expr::App(p) => {
                go(&p.0, out);
                go(&p.1, out);
            }
            _ => {}
        }
    }
    let mut out = Vec::new();
    let (nodes, _) = parse_validated(limits::cli().parse_depth, src.as_bytes());
    if let Some(e) = ast::to_expr(src.as_bytes(), &nodes) {
        go(&e, &mut out);
    }
    out
}

const ASK_FUEL: u64 = 10_000_000;

fn joined(a: &[u8], n: &[u8]) -> Vec<u8> {
    let mut out = a.to_vec();
    out.extend_from_slice(n);
    out
}

/// An expression whose names in `names` are the call's own: globals of the copy that no program can name.
fn with_names(e: Expr, names: &[Vec<u8>], mine: &[u8]) -> Expr {
    match e {
        Expr::Sym(n, sp) if names.contains(&n) => Expr::Sym(joined(mine, &n), sp),
        Expr::App(p) => {
            let (f, a) = *p;
            Expr::App(Box::new((with_names(f, names, mine), with_names(a, names, mine))))
        }
        other => other,
    }
}
