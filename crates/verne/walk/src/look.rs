//! Reading a moment: the names in scope, their values, and what an expression gives there. Nothing here changes
//! the run: an expression runs on a copy.

use ast::{spine, Expr};
use base::values::{Outcome, Value};
use eval::eval_ir::{entry, room, s_run, start_state, uncaught, Frame, Run};
use eval::process::{BindingKind, Cell, Global, Process};
use lower::run::{begin_one, Begun};
use syntax::validate::parse_validated;

use crate::lines::from_source;
use crate::run::{copy_process, Seen, Walk};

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

fn inside(v: &Value, heap: &[Cell], depth: usize, out: &mut Vec<u8>) {
    match v {
        Value::Tuple(xs) => {
            out.push(b'(');
            for (i, x) in xs.iter().enumerate() {
                if i > 0 {
                    out.extend_from_slice(b", ");
                }
                inside(x, heap, depth, out);
            }
            if xs.len() == 1 {
                out.push(b',');
            }
            out.push(b')');
        }
        Value::Instance(d, n, t) => match &**t {
            Value::Tuple(xs) if *d as u64 != eval::builtins::INTRINSIC_DECL => {
                out.extend_from_slice(n);
                fields(xs, heap, depth, out);
            }
            _ => eval::builtins::show_value(out, v),
        },
        Value::Ref(_, c, n) => {
            out.extend_from_slice(n);
            match heap.get(*c as usize) {
                Some(cell) if depth > 0 => fields(&cell.fields, heap, depth - 1, out),
                _ => out.extend_from_slice(b"(...)"),
            }
        }
        _ => eval::builtins::show_value(out, v),
    }
}

fn fields(xs: &[Value], heap: &[Cell], depth: usize, out: &mut Vec<u8>) {
    out.push(b'(');
    for (i, x) in xs.iter().enumerate() {
        if i > 0 {
            out.extend_from_slice(b", ");
        }
        if let Value::Ref(_, c, _) = x {
            inside(x, heap, depth, out);
            out.extend_from_slice(format!(" #{}", object(*c)).as_bytes());
        } else {
            inside(x, heap, depth, out);
        }
    }
    out.push(b')');
}

/// A value as text. A mutable instance is shown with its fields as they are now.
pub fn show(v: &Value, heap: &[Cell]) -> String {
    let mut out = Vec::new();
    inside(v, heap, 3, &mut out);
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
            Some(Some(Value::Function(_, n))) => Some(n.clone()),
            Some(Some(Value::Type(_, n))) => Some(n.clone()),
            _ => Some(b"?".to_vec()),
        }
    }

    /// The arguments' names of activation `i`, as slots from 1.
    pub fn arguments(&self, i: usize) -> Vec<usize> {
        match self.frame(i) {
            Some((code, _)) if code > 0 => (2..=self.code(code).nargs).collect(),
            _ => Vec::new(),
        }
    }

    /// The names in scope in activation `i`, each once, with their values. A name without a value yet has none.
    pub fn locals(&self, i: usize) -> Vec<Local> {
        let mut out: Vec<Local> = Vec::new();
        let Some((code, f)) = self.frame(i) else { return out };
        let ci = self.code(code);
        let m = self.now.acts[i].mark as usize;
        let t = self.table(code);
        let known = if m > 0 && m <= t.marks.len() { t.marks[m - 1].scope.as_ref() } else { None };
        let slots: Vec<usize> = match known {
            Some(s) => s.clone(),
            None => (1..=ci.slotnames.len()).collect(),
        };
        for k in slots {
            if k == 0 || k > ci.slotnames.len() || !from_source(&ci.slotnames[k - 1]) {
                continue;
            }
            let name = ci.slotnames[k - 1].clone();
            let value = f.slots.get(k - 1).cloned().flatten();
            // Without a known scope, an inner variable of the same name hides the outer one.
            match out.iter_mut().find(|l| l.name == name) {
                Some(l) => {
                    if value.is_some() {
                        l.slot = k;
                        l.value = value;
                    }
                }
                None => out.push(Local { name, slot: k, value }),
            }
        }
        out
    }

    pub fn globals(&self) -> &[Global] {
        &self.now.state.m.process.globals
    }

    /// The globals that hold data, and not a function or a type.
    pub fn data(&self) -> Vec<(&[u8], &Value)> {
        self.globals()
            .iter()
            .filter(|g| from_source(&g.name))
            .filter_map(|g| held(&g.kind).map(|v| (&g.name[..], v)))
            .filter(|(_, v)| !matches!(v, Value::Function(_, _) | Value::Type(_, _)))
            .collect()
    }

    // ---- Watches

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

    /// The watch for a path, `x` or `x.f.g`, as its names stand here; or why there is none.
    pub fn watch(&self, path: &str) -> Result<Watch, String> {
        let mut parts = path.split('.');
        let first = parts.next().unwrap().trim();
        let i = self.now.acts.len() - 1;
        let mut w = match self.locals(i).into_iter().find(|l| l.name == first.as_bytes()) {
            Some(l) => Watch::Slot(self.now.acts[i].born, l.slot),
            None => match self.globals().iter().find(|g| g.name == first.as_bytes()) {
                Some(_) => Watch::Global(first.as_bytes().to_vec()),
                None => return Err(format!("there is no `{first}` here")),
            },
        };
        for f in parts {
            let f = f.trim();
            let v = match self.seen(&w) {
                Some(v) => v.clone(),
                None => return Err(format!("nothing before `.{f}` has a value here")),
            };
            match v {
                Value::Ref(d, c, n) => {
                    let decl = &self.now.state.m.process.defs.decls[d as usize];
                    match decl.fields.iter().position(|x| x == f.as_bytes()) {
                        Some(k) => w = Watch::Field(c as usize, k),
                        None => return Err(format!("a {} has no field `{f}`", text(&n))),
                    }
                }
                _ => return Err(format!("what is before `.{f}` can't change: it isn't a mutable struct")),
            }
        }
        Ok(w)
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
                if !same(self.seen(w), was.as_ref()) {
                    let new = self.seen(w).cloned();
                    // An activation that isn't there yet, or no more, isn't a change.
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
        let (nodes, found) = parse_validated(limits::cli().parse_depth, src.as_bytes());
        if found.iter().any(|d| !d.warning) {
            return Err("that isn't Julia".to_string());
        }
        let Some(top) = ast::to_expr(src.as_bytes(), &nodes) else { return Err("that isn't Julia".to_string()) };
        let (_, mut kids) = spine(top);
        if kids.len() != 1 {
            return Err("give one expression".to_string());
        }
        let mut p = copy_process(&self.now.state.m.process);
        p.bodies = self.now.bodies.clone().or(p.bodies);
        let mut names = Vec::new();
        for l in self.locals(self.now.acts.len() - 1) {
            if let Some(v) = l.value {
                p.globals.push(Global { name: here(&l.name), kind: BindingKind::Assigned(v) });
                names.push(l.name);
            }
        }
        let e = with_names(kids.pop().unwrap(), &names);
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
                        Err(text(&why).replace(HERE, ""))
                    }
                    Run::OutOfFuel => Err("it ran too long".to_string()),
                }
            }
        }
    }

    /// Whether `src` is true here. An expression that throws, or whose names aren't here, isn't.
    pub fn holds(&self, src: &str) -> bool {
        matches!(self.ask(src), Ok((Value::Bool(true), _, _)))
    }

    pub fn at_a_line(&self) -> bool {
        self.now.seen == Seen::Line
    }
}

const ASK_FUEL: u64 = 10_000_000;
const HERE: &str = "local ";

fn here(n: &[u8]) -> Vec<u8> {
    let mut out = HERE.as_bytes().to_vec();
    out.extend_from_slice(n);
    out
}

/// An expression whose names in `names` are the call's own: globals of the copy that no program can name.
fn with_names(e: Expr, names: &[Vec<u8>]) -> Expr {
    match e {
        Expr::Sym(n, sp) if names.contains(&n) => Expr::Sym(here(&n), sp),
        Expr::App(p) => {
            let (f, a) = *p;
            Expr::App(Box::new((with_names(f, names), with_names(a, names))))
        }
        other => other,
    }
}
