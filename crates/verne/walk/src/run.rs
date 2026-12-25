//! A run of the real machine that can be left, kept and taken up again. `Walk::step` makes one move of
//! `eval::eval_ir`'s machine (`s_listen` with room for one move), the one that `verne --machine` runs on; the loop
//! over a program's top-level statements is `lower::run`'s, from the same public pieces. Everything else here only
//! reads the state.
//!
//! The clock counts steps. A step is a move, or the moment when a line starts right where a call came back to.
//! A run is a function of its source, so a place in it is a number on the clock, and going back is going forward
//! again from a kept state.

use ast::{copy_expr, fold, spine, Expr};
use base::values::{Exception, Outcome, Value};
use cli::Ending;
use eval::eval_ir::{entry, room, s_listen, start_state, take_events, uncaught, Dest, Frame, Handler, Machine, Run, State, Suspended};
use eval::process::{start, BindingKind, Cell, Defs, Event, Gen, Global, Process, Stream};
use ir::{CodeInfo, Stmt};
use lower::run::{all_names, begin_one, lower_stmt_warns, names, Begun, Ended};
use syntax::tree::Head;
use syntax::validate::parse_validated;

use crate::lines::{self, Quality, Table};

pub const NEVER: u64 = u64::MAX;

/// A program ready to run: what `verne FILE` makes of a file before it runs it (`cli`'s `prepare`).
pub struct Program {
    pub src: Vec<u8>,
    /// The file's names, in full and as Julia shows it.
    pub full: Vec<u8>,
    pub shown: Vec<u8>,
    /// Each top-level statement, with the number of the top-level child it is in.
    pub stmts: Vec<(Expr, u64)>,
    pub nodes: Vec<syntax::tree::Node>,
    pub broken: bool,
    pub error: Option<usize>,
    /// The end of a program that has no statement to run.
    pub stillborn: bool,
    pub fuel: u64,
}

impl Program {
    /// How many lines the source has.
    pub fn lines(&self) -> usize {
        let n = self.src.split(|b| *b == b'\n').count();
        if self.src.last() == Some(&b'\n') { n - 1 } else { n }
    }

    pub fn new(src: Vec<u8>, full: Vec<u8>, shown: Vec<u8>, fuel: u64) -> Program {
        let (all, found) = parse_validated(limits::cli().parse_depth, &src);
        let broken = found.iter().any(|d| !d.warning);
        let mut error = None;
        let mut stillborn = false;
        let nodes = if broken {
            error = cli::err_byte(&all).map(|b| cli::lines::line_at(&src, b));
            match cli::before_error(&all) {
                Some(kept) => kept,
                None => {
                    stillborn = true;
                    Vec::new()
                }
            }
        } else {
            all
        };
        let mut stmts = Vec::new();
        match if stillborn { None } else { ast::to_expr(&src, &nodes) } {
            None => stillborn = true,
            Some(top) => {
                let (_, mut kids) = spine(top);
                kids.reverse();
                for (k, e) in kids.into_iter().enumerate() {
                    let (h, mut ks) = spine(e);
                    if matches!(h, Expr::Head(Head::Toplevel, _)) {
                        ks.reverse();
                        for c in ks {
                            stmts.push((c, k as u64 + 1));
                        }
                    } else {
                        stmts.push((fold(h, ks), k as u64 + 1));
                    }
                }
            }
        }
        Program { src, full, shown, stmts, nodes, broken, error, stillborn, fuel }
    }
}

/// A begun top-level statement's code: the same each time the run gets there.
pub struct Lowered {
    pub ci: CodeInfo,
    pub table: Table,
    /// How many bodies there were before it.
    pub before: usize,
    pub defines: bool,
    pub quality: Quality,
    /// What it was lowered with, to lower it again: how many globals there were, which of them held a value,
    /// and the naming state.
    pub known: Vec<bool>,
    pub counter: u64,
    pub reserved: usize,
}

/// An activation, as the walk sees it.
#[derive(Clone, Copy)]
pub struct Act {
    /// The clock when it was entered: its name.
    pub born: u64,
    /// The clock at the start of its current line, and of the one before; `NEVER` if there was none.
    pub last: u64,
    pub prev: u64,
    /// The line that the code it is at belongs to, as a mark of its table, from 1; and the clock since when. After
    /// a nested block that is the line around it, which had started before.
    pub mark: u32,
    pub since: u64,
    /// The last line start of a call that came back into it, while it has no line itself.
    pub carried: u64,
}

/// What a step did, for someone who watches lines.
#[derive(Clone, Copy, PartialEq)]
pub enum Seen {
    Quiet,
    /// A line starts here.
    Line,
    /// A call came back into the middle of a line.
    Back,
    /// The run is over.
    End,
}

/// One moment of a run: the machine's state, and the walk's own notes. The bodies are the first `bodies` of all.
pub struct Moment {
    pub state: State,
    /// How many top-level statements have begun; the machine runs the last of them.
    pub begun: usize,
    pub bodies: Option<Vec<CodeInfo>>,
    pub clock: u64,
    pub moves: u64,
    /// How many stops there were (`Line`, `Back`, `End`): people's count of steps.
    pub stops: u64,
    pub seen: Seen,
    pub acts: Vec<Act>,
    /// A line starts at this very place, once the call's return has been seen.
    pub pending: bool,
    /// After `Back`: the start of the last line of the call that came back.
    pub came_from: u64,
    pub this_stop: u64,
    pub prev_stop: u64,
    /// The last line start in any call, and the one before it.
    pub this_line: u64,
    pub prev_line: u64,
    /// How much of the output there is.
    pub out_len: usize,
    pub ended: Option<Ending>,
    /// Which top-level child stopped the run, or 0.
    pub stopped_by: u64,
}

pub struct Kept {
    moment: Moment,
    bodies: Option<usize>,
}

pub struct Walk {
    pub program: Program,
    pub now: Moment,
    pub lowered: Vec<Lowered>,
    pub all_bodies: Vec<CodeInfo>,
    pub tables: Vec<Table>,
    /// All that was ever written, as file descriptor and bytes. A moment has the first `out_len` of it.
    pub log: Vec<(u32, Vec<u8>)>,
    pub kept: Vec<Kept>,
    /// A state is kept each time the clock passes a multiple of `gap`.
    pub gap: u64,
    pub keep_at_most: usize,
    /// States kept on the way to the last place gone back to, closer and closer to it: the next step back is near.
    near: Vec<Kept>,
}

/// How many waiting calls and objects all kept states may hold together: about a gigabyte.
const ROOM: usize = 1_000_000;

/// How near to a place the last of the states kept on the way to it is.
const NEAR: u64 = 2048;

// ---- Copies. The machine's own types derive none.

fn copy_frame(f: &Frame) -> Frame {
    Frame { slots: f.slots.clone(), values: f.values.clone(), handlers: f.handlers.iter().map(|h| Handler { target: h.target, world: h.world }).collect() }
}

fn copy_dest(d: &Dest) -> Dest {
    match d {
        Dest::ToSsa(i) => Dest::ToSsa(*i),
        Dest::ToPlace(t) => Dest::ToPlace(t.clone()),
    }
}

pub fn copy_node(n: &types::Node) -> types::Node {
    use types::Node::*;
    match n {
        Any => Any,
        Bottom => Bottom,
        Nominal(d) => Nominal(*d),
        Union(xs) => Union(xs.clone()),
        Tuple(xs) => Tuple(xs.clone()),
        Vararg(xs, t) => Vararg(xs.clone(), *t),
        TypeOf(t) => TypeOf(*t),
        TypeEgal(t, k) => TypeEgal(*t, *k),
    }
}

pub fn copy_param(p: &types::Param) -> types::Param {
    use types::Param::*;
    match p {
        Declared(d) => Declared(*d),
        Ty(t) => Ty(*t),
        IntValue(w) => IntValue(*w),
        BoolValue(b) => BoolValue(*b),
        SymValue(s) => SymValue(s.clone()),
    }
}

pub fn copy_decl(d: &types::Decl) -> types::Decl {
    types::Decl {
        name: d.name.clone(),
        sup: d.sup,
        flags: d.flags,
        size: d.size,
        fields: d.fields.clone(),
        ftypes: d.ftypes.clone(),
        wrapper: d.wrapper,
        params: d.params.iter().map(copy_param).collect(),
        name_module: d.name_module,
        name_init: d.name_init,
    }
}

pub fn copy_entry(e: &dispatch::Entry) -> dispatch::Entry {
    dispatch::Entry { sig: e.sig, method: e.method, min: e.min, max: e.max }
}

/// A copy's cache of calls is empty: it isn't part of the state (`Defs`' model leaves it out).
fn copy_defs(d: &Defs) -> Defs {
    Defs {
        store: d.store.iter().map(copy_node).collect(),
        decls: d.decls.iter().map(copy_decl).collect(),
        table: d.table.iter().map(copy_entry).collect(),
        world: d.world,
        cache: dispatch::new_cache(),
    }
}

pub fn copy_process(p: &Process) -> Process {
    Process {
        globals: p.globals.iter().map(|g| Global { name: g.name.clone(), kind: g.kind.clone() }).collect(),
        trace: Vec::new(),
        defs: copy_defs(&p.defs),
        bodies: None,
        heap: p.heap.iter().map(|c| Cell { decl: c.decl, name: c.name.clone(), fields: c.fields.clone() }).collect(),
        naming: Gen { counter: p.naming.counter, reserved: p.naming.reserved.clone() },
        excs: p.excs.clone(),
    }
}

pub fn copy_state(s: &State) -> State {
    State {
        code: s.code,
        pc: s.pc,
        fuel: s.fuel,
        m: Machine { frame: copy_frame(&s.m.frame), process: copy_process(&s.m.process), world: s.m.world },
        callers: s
            .callers
            .iter()
            .map(|c| Suspended { code: c.code, pc: c.pc, fuel: c.fuel, frame: copy_frame(&c.frame), world: c.world, dest: copy_dest(&c.dest) })
            .collect(),
    }
}

fn copy_ending(e: &Ending) -> Ending {
    match e {
        Ending::Ran(Outcome::Ok(v)) => Ending::Ran(Outcome::Ok(v.clone())),
        Ending::Ran(Outcome::Thrown(x)) => Ending::Ran(Outcome::Thrown(x.clone())),
        Ending::SyntaxError => Ending::SyntaxError,
        Ending::TooLarge => Ending::TooLarge,
        Ending::RanOut => Ending::RanOut,
        Ending::LoweringError(x) => Ending::LoweringError(copy_error(x)),
    }
}

fn copy_error(x: &cli::ScopeError) -> cli::ScopeError {
    use cli::ScopeError::*;
    match x {
        Conflict(g, n) => Conflict(*g, n.clone()),
        ShortTuple => ShortTuple,
        RepeatedKw => RepeatedKw,
        InvalidSyntax => InvalidSyntax,
        OuterMissing => OuterMissing,
        DupParam(n) => DupParam(n.clone()),
    }
}

impl Moment {
    fn copy(&self, bodies: Option<Vec<CodeInfo>>) -> Moment {
        Moment {
            state: copy_state(&self.state),
            begun: self.begun,
            bodies,
            clock: self.clock,
            moves: self.moves,
            stops: self.stops,
            seen: self.seen,
            acts: self.acts.clone(),
            pending: self.pending,
            came_from: self.came_from,
            this_stop: self.this_stop,
            prev_stop: self.prev_stop,
            this_line: self.this_line,
            prev_line: self.prev_line,
            out_len: self.out_len,
            ended: self.ended.as_ref().map(copy_ending),
            stopped_by: self.stopped_by,
        }
    }

    pub fn depth(&self) -> usize {
        self.state.callers.len()
    }

    /// Whether a throw or a limit ended the run.
    pub fn cut_short(&self) -> bool {
        matches!(self.ended, Some(Ending::Ran(Outcome::Thrown(_)) | Ending::RanOut))
    }

    pub fn act(&self) -> &Act {
        &self.acts[self.acts.len() - 1]
    }
}

/// No statement: what the machine holds before the first one begins.
fn empty_code() -> CodeInfo {
    CodeInfo { code: Vec::new(), slotnames: Vec::new(), nargs: 0, isva: false, site: None }
}

impl Walk {
    pub fn new(program: Program) -> Walk {
        let mut w = Walk::bare(program);
        if w.program.stillborn {
            w.now.ended = Some(Ending::SyntaxError);
            w.now.seen = Seen::End;
            return w;
        }
        w.begin(start());
        w.keep();
        w
    }

    /// A walk whose run hasn't begun.
    pub fn bare(program: Program) -> Walk {
        let state = start_state(0, entry(&empty_code(), start()));
        let now = Moment {
            state,
            begun: 0,
            bodies: None,
            clock: 0,
            moves: 0,
            stops: 0,
            seen: Seen::Quiet,
            acts: vec![Act { born: 0, last: NEVER, prev: NEVER, mark: 0, since: 0, carried: NEVER }],
            pending: false,
            came_from: NEVER,
            this_stop: NEVER,
            prev_stop: NEVER,
            this_line: NEVER,
            prev_line: NEVER,
            out_len: 0,
            ended: None,
            stopped_by: 0,
        };
        Walk { program, now, lowered: Vec::new(), all_bodies: Vec::new(), tables: Vec::new(), log: Vec::new(), kept: Vec::new(), gap: 1024, keep_at_most: 64, near: Vec::new() }
    }

    // ---- The program's statements, one after another

    /// The next statement begins in process `p`, which holds the program's bodies; or the run is over.
    fn begin(&mut self, p: Process) {
        let i = self.now.begun;
        if i >= self.program.stmts.len() {
            self.over(Ended::Ran(Outcome::Ok(Value::Nothing)), p, 0);
            return;
        }
        let child = self.program.stmts[i].1;
        let first_time = self.lowered.len() == i;
        let note = if first_time { Some(self.lower(i, &p)) } else { None };
        match begin_one(copy_expr(&self.program.stmts[i].0), p) {
            Begun::Stops(x, q) => self.over(x, q, child),
            Begun::Runs(ci, bodies, p1) => {
                if let Some(mut l) = note {
                    l.ci = ci.clone();
                    self.lowered.push(l);
                }
                self.now.state = start_state(self.program.fuel, entry(&ci, p1));
                self.now.bodies = bodies;
                self.now.begun = i + 1;
                self.take_output();
                // Each statement at the top has names of its own.
                self.now.acts[0].born = self.now.clock;
                self.now.acts[0].carried = NEVER;
                self.arrive();
            }
        }
    }

    /// What statement `i` lowers to in process `p`, with its lines; the bodies it adds are kept.
    pub fn lower(&mut self, i: usize, p: &Process) -> Lowered {
        let known = names(&p.globals);
        let others = all_names(&p.globals);
        let before = match &p.bodies {
            Some(b) => b.len(),
            None => 0,
        };
        let held = p.globals.iter().map(|g| matches!(g.kind, BindingKind::Assigned(_))).collect();
        self.lower_with(i, &known, &others, &p.naming, before, held)
    }

    pub fn lower_with(&mut self, i: usize, known: &[Vec<u8>], others: &[Vec<u8>], naming: &Gen, before: usize, held: Vec<bool>) -> Lowered {
        let e = copy_expr(&self.program.stmts[i].0);
        let defines = lines::defines(&e);
        let (r, fresh, _, _, _) = lower_stmt_warns(known, others, naming, before, copy_expr(&e));
        let ci = match r {
            Ok(ci) => ci,
            Err(_) => empty_code(),
        };
        let how = lines::How { src: &self.program.src, known, others, naming, before };
        let (table, tables, quality) = lines::tables(&how, &e, &ci, &fresh);
        self.all_bodies.truncate(before);
        self.tables.truncate(before);
        self.all_bodies.extend(fresh);
        self.tables.extend(tables);
        Lowered { ci, table, before, defines, quality, known: held, counter: naming.counter, reserved: naming.reserved.len() }
    }

    /// The run is over: as `lower::run` ends it, then `cli`.
    fn over(&mut self, x: Ended, p: Process, child: u64) {
        self.now.state.m.process = p;
        self.take_output();
        let ending = match x {
            Ended::Ran(o) => Ending::Ran(o),
            Ended::LoweringError(e) => Ending::LoweringError(e),
            Ended::RanOut => Ending::RanOut,
        };
        let ending = match ending {
            Ending::Ran(Outcome::Ok(_)) if self.program.broken => Ending::SyntaxError,
            other => other,
        };
        self.now.ended = Some(ending);
        self.now.stopped_by = child;
        self.now.pending = false;
        self.stop(Seen::End);
    }

    /// A statement's run is over: `lower::run`'s `end_one` and `end_run`.
    fn finish(&mut self, r: Run) {
        let child = self.program.stmts[self.now.begun - 1].1;
        let mut bodies = None;
        std::mem::swap(&mut bodies, &mut self.now.bodies);
        let mut p = start();
        std::mem::swap(&mut p, &mut self.now.state.m.process);
        let r = match r {
            Run::Finished(Outcome::Thrown(Exception::Exhausted)) if bodies.is_some() => Run::OutOfFuel,
            other => other,
        };
        match r {
            Run::OutOfFuel => {
                p.bodies = bodies;
                self.over(Ended::RanOut, p, child);
            }
            Run::Finished(Outcome::Thrown(y)) => {
                let y = uncaught(y, &mut p, &bodies);
                p.bodies = bodies;
                self.over(Ended::Ran(Outcome::Thrown(y)), p, child);
            }
            Run::Finished(Outcome::Ok(_)) => {
                p.bodies = bodies;
                self.begin(p);
            }
        }
    }

    // ---- One step

    pub fn code(&self, k: usize) -> &CodeInfo {
        if k == 0 { &self.lowered[self.now.begun - 1].ci } else { &self.all_bodies[k - 1] }
    }

    /// How much the tables of code `k` know: those of one top-level statement are made together.
    pub fn quality(&self, k: usize) -> Quality {
        if k == 0 {
            return self.lowered[self.now.begun - 1].quality;
        }
        self.lowered.iter().rev().find(|l| l.before < k).map_or(Quality::Coarse, |l| l.quality)
    }

    pub fn table(&self, k: usize) -> &Table {
        if k == 0 { &self.lowered[self.now.begun - 1].table } else { &self.tables[k - 1] }
    }

    fn stop(&mut self, seen: Seen) {
        self.now.seen = seen;
        self.now.stops += 1;
        self.now.prev_stop = self.now.this_stop;
        self.now.this_stop = self.now.clock;
    }

    /// The line that starts where the machine is, if one does.
    fn starts(&self) -> u32 {
        let s = &self.now.state;
        let t = self.table(s.code);
        if s.pc < t.starts.len() { t.starts[s.pc] } else { 0 }
    }

    /// The machine has come to a new place: whether a line starts there.
    fn arrive(&mut self) {
        let mark = self.starts();
        if mark == 0 || (self.now.state.code == 0 && self.now.state.pc == 1 && self.lowered[self.now.begun - 1].defines) {
            self.settle();
            return;
        }
        let clock = self.now.clock;
        let n = self.now.acts.len();
        let a = &mut self.now.acts[n - 1];
        a.prev = a.last;
        a.last = clock;
        a.mark = mark;
        a.since = clock;
        self.now.prev_line = self.now.this_line;
        self.now.this_line = clock;
        self.stop(Seen::Line);
    }

    /// The line of the code that runs next, where no line starts.
    fn settle(&mut self) {
        let s = &self.now.state;
        let t = self.table(s.code);
        let mark = if s.pc < t.owner.len() { t.owner[s.pc] } else { 0 };
        let clock = self.now.clock;
        let n = self.now.acts.len();
        let a = &mut self.now.acts[n - 1];
        if a.mark != mark {
            a.mark = mark;
            a.since = clock;
        }
    }

    /// What the process wrote is taken out and kept, as `cli`'s session takes it.
    fn take_output(&mut self) {
        if self.now.state.m.process.trace.is_empty() {
            return;
        }
        for e in take_events(&mut self.now.state) {
            let (file, bytes) = match e {
                Event::Write(Stream::Stdout, b) => (1, b),
                Event::Write(Stream::Stderr, b) => (2, b),
                Event::Log(l) => {
                    let mut line = Vec::new();
                    cli::render_log(&self.program.shown, &self.program.src, &l, &mut line);
                    (2, line)
                }
                Event::Uncaught(_) => continue,
            };
            let k = self.now.out_len;
            if k < self.log.len() {
                // The run was here before. If it does something else now, nothing that a walk says holds.
                if self.log[k].0 != file || self.log[k].1 != bytes {
                    eprintln!("walk: this run isn't the same the second time (output {k}, clock {})", self.now.clock);
                    std::process::exit(70);
                }
            } else {
                self.log.push((file, bytes));
            }
            self.now.out_len += 1;
        }
    }

    /// One step of the run.
    pub fn step(&mut self) -> Seen {
        if self.now.ended.is_some() {
            return Seen::End;
        }
        self.now.clock += 1;
        self.now.seen = Seen::Quiet;
        if self.now.pending {
            self.now.pending = false;
            self.arrive();
            return self.now.seen;
        }
        self.now.moves += 1;
        let before = self.now.depth();
        let ci = &self.lowered[self.now.begun - 1].ci;
        let r = s_listen(1, room(), ci, &self.now.bodies, &mut self.now.state);
        self.take_output();
        if let Some(r) = r {
            self.finish(r);
            self.maybe_keep();
            return self.now.seen;
        }
        let after = self.now.depth();
        if after > before {
            self.now.acts.push(Act { born: self.now.clock, last: NEVER, prev: NEVER, mark: 0, since: self.now.clock, carried: NEVER });
            self.arrive();
        } else if after < before {
            let mut from = NEVER;
            while self.now.acts.len() > after + 1 {
                let a = self.now.acts.pop().unwrap();
                from = if a.last != NEVER {
                    a.last
                } else if a.carried != NEVER {
                    a.carried
                } else {
                    from
                };
            }
            let n = self.now.acts.len();
            if from != NEVER && self.now.acts[n - 1].last != NEVER {
                self.now.came_from = from;
                // If a line starts right here, that is the next step, and this is still the call's line.
                // It is also the call's line if nothing of that line is left, as after the last call of a block.
                self.now.pending = self.starts() != 0;
                self.stop(Seen::Back);
            } else {
                if from != NEVER {
                    self.now.acts[n - 1].carried = from;
                }
                self.arrive();
            }
        } else {
            self.arrive();
        }
        self.maybe_keep();
        self.now.seen
    }

    // ---- Kept states

    fn maybe_keep(&mut self) {
        if self.now.clock % self.gap == 0 && self.now.ended.is_none() {
            let last = self.kept.last().map(|k| k.moment.clock);
            if last.is_none() || last.unwrap() < self.now.clock {
                self.keep();
            }
        }
    }

    fn keep(&mut self) {
        let bodies = self.now.bodies.as_ref().map(|b| b.len());
        self.kept.push(Kept { moment: self.now.copy(None), bodies });
        let held = |k: &Kept| k.moment.state.callers.len() + k.moment.state.m.process.heap.len();
        while self.kept.len() > self.keep_at_most || (self.kept.len() > 2 && self.kept.iter().map(held).sum::<usize>() > ROOM) {
            self.gap *= 2;
            let gap = self.gap;
            let first = self.kept[0].moment.clock;
            self.kept.retain(|k| k.moment.clock == first || k.moment.clock % gap == 0);
        }
    }

    /// Keeps the state here, if it is later than the last one kept.
    pub fn keep_here(&mut self) {
        if self.kept.last().map(|k| k.moment.clock) < Some(self.now.clock) {
            self.keep();
        }
    }

    /// Gives each top-level statement `n` more steps. An activation starts with the fuel its caller has left, and a
    /// caller goes on with its own, so with `n` more from the start each would have `n` more now: that is what all
    /// kept states get. A run that the limit had ended goes on from the step before.
    pub fn more(&mut self, n: u64) -> bool {
        let cut = matches!(self.now.ended, Some(Ending::RanOut)) && self.now.clock > 0;
        self.program.fuel += n;
        let give = |s: &mut State| {
            s.fuel += n;
            for c in s.callers.iter_mut() {
                c.fuel += n;
            }
        };
        for k in self.kept.iter_mut().chain(self.near.iter_mut()) {
            give(&mut k.moment.state);
        }
        if cut {
            // The step that found no fuel left didn't move the machine.
            let c = self.now.clock - 1;
            self.go(c);
        } else if self.now.ended.is_none() {
            give(&mut self.now.state);
        }
        cut
    }

    /// To the end by the last kept state, whatever is near.
    pub fn end_from_kept(&mut self) {
        self.take_up(self.kept.len() - 1);
        self.near.clear();
        self.end();
    }

    /// Forgets all kept states but the run's start.
    pub fn forget(&mut self) {
        self.kept.truncate(1);
        self.near.clear();
    }

    pub fn kept_clocks(&self) -> Vec<u64> {
        self.kept.iter().map(|k| k.moment.clock).collect()
    }

    /// Takes up kept state `i`.
    pub fn take_up(&mut self, i: usize) {
        self.take(i, false);
    }

    fn take(&mut self, i: usize, near: bool) {
        let k = if near { &self.near[i] } else { &self.kept[i] };
        let bodies = k.bodies.map(|n| self.all_bodies[..n].to_vec());
        self.now = k.moment.copy(bodies);
    }

    /// Goes to `clock`, or to the end if the run is shorter.
    pub fn go(&mut self, clock: u64) {
        if clock < self.now.clock {
            let i = self.kept.iter().rposition(|k| k.moment.clock <= clock).unwrap_or(0);
            let j = self.near.iter().rposition(|k| k.moment.clock <= clock);
            match j {
                Some(j) if self.near[j].moment.clock > self.kept[i].moment.clock => {
                    self.near.truncate(j + 1);
                    self.take(j, true);
                }
                _ => {
                    self.near.clear();
                    self.take(i, false);
                }
            }
            // On a long way, states are kept at half of what is left, and half again, if they are small.
            let small = self.now.state.callers.len() + self.now.state.m.process.heap.len() < 20_000;
            let mut mark = (clock - self.now.clock) / 2;
            while small && mark >= NEAR && self.now.ended.is_none() {
                while clock - self.now.clock > mark && self.now.ended.is_none() {
                    self.step();
                }
                let bodies = self.now.bodies.as_ref().map(|b| b.len());
                self.near.push(Kept { moment: self.now.copy(None), bodies });
                mark /= 2;
            }
        }
        while self.now.clock < clock && self.now.ended.is_none() {
            self.step();
        }
    }

    // ---- Steps for people

    /// To the next stop of any kind.
    pub fn enter(&mut self) -> Seen {
        loop {
            let seen = self.step();
            if seen != Seen::Quiet {
                return seen;
            }
        }
    }

    /// To the next line of this call, or back to its caller; the calls on the way run to their ends.
    pub fn next(&mut self) -> Seen {
        let d = self.now.depth();
        loop {
            let seen = self.step();
            let here = self.now.depth();
            if seen == Seen::End || (seen == Seen::Line && here <= d) || (seen == Seen::Back && here < d) {
                return seen;
            }
        }
    }

    /// To where this call comes back to.
    pub fn out(&mut self) -> Seen {
        let d = self.now.depth();
        loop {
            let seen = self.step();
            if seen == Seen::End || (seen != Seen::Quiet && self.now.depth() < d) {
                return seen;
            }
        }
    }

    /// To the run's end.
    pub fn end(&mut self) {
        while self.now.ended.is_none() {
            self.step();
        }
    }

    /// The stop that `back` goes to. From a line's start: the line before it in this call, or, at the call's first
    /// line, the line that made the call. From the middle of a line: into the call that has just come back. From
    /// the end: the last line at the top, or, if a throw or a limit ended the run, the last stop before that.
    pub fn before(&self) -> Option<u64> {
        let m = &self.now;
        let at = match m.seen {
            Seen::Back => m.came_from,
            Seen::End => {
                // A run that a throw or a limit ended is best looked at where that happened.
                let thrown = m.cut_short();
                if thrown || m.acts[0].last == NEVER { m.prev_stop } else { m.acts[0].last }
            }
            _ => {
                let a = m.act();
                let mut at = if m.seen == Seen::Line { a.prev } else { a.last };
                let mut i = m.acts.len() - 1;
                while at == NEVER && i > 0 {
                    i -= 1;
                    at = m.acts[i].last;
                }
                at
            }
        };
        if at == NEVER { None } else { Some(at) }
    }

    pub fn back(&mut self) -> bool {
        match self.before() {
            Some(c) => {
                self.go(c);
                true
            }
            None => false,
        }
    }

    /// The line that ran before this place, whatever call it is in.
    pub fn back_into(&mut self) -> bool {
        let c = match self.now.seen {
            Seen::Line => self.now.prev_line,
            Seen::End if self.now.cut_short() => self.now.prev_stop,
            _ => self.now.this_line,
        };
        if c == NEVER {
            return false;
        }
        self.go(c);
        true
    }

    /// To the line that called this activation.
    pub fn back_out(&mut self) -> bool {
        let mut i = self.now.acts.len() - 1;
        while i > 0 {
            i -= 1;
            if self.now.acts[i].last != NEVER {
                let c = self.now.acts[i].since;
                self.go(c);
                return true;
            }
        }
        false
    }

    /// To stop number `n`, from 1, or to the end.
    pub fn go_to_stop(&mut self, n: u64) {
        if n <= self.now.stops {
            let mut i = self.kept.len() - 1;
            while i > 0 && self.kept[i].moment.stops >= n {
                i -= 1;
            }
            self.take_up(i);
        }
        while (self.now.stops < n || self.now.seen == Seen::Quiet) && self.now.ended.is_none() {
            self.step();
        }
    }

    // ---- What the machine would do next

    /// Where a store in the statement about to run goes, if it is one: for messages.
    pub fn next_statement(&self) -> Option<&Stmt> {
        let s = &self.now.state;
        let c = &self.code(s.code).code;
        if s.pc >= 1 && s.pc <= c.len() { Some(&c[s.pc - 1]) } else { None }
    }

    /// The run's report at its end, and its exit status, as `verne FILE` gives them.
    pub fn report(&self) -> (Vec<u8>, u8) {
        let mut err = Vec::new();
        let Some(ending) = &self.now.ended else { return (err, 0) };
        let line = match cli::lines::stmt_line(&self.program.src, &self.program.nodes, self.now.stopped_by) {
            Some(l) => Some(l),
            None => self.program.error,
        };
        cli::stderr_report(&self.program.full, &self.program.shown, &self.program.src, ending, &line, &mut err);
        (err, cli::exit_code(ending))
    }

    /// The output so far, on one descriptor.
    pub fn output(&self, file: u32) -> Vec<u8> {
        let mut out = Vec::new();
        for (f, b) in &self.log[..self.now.out_len] {
            if *f == file {
                out.extend_from_slice(b);
            }
        }
        out
    }
}
