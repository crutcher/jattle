//! What a person types, and what they see.

use base::values::{Outcome, Value};
use cli::Ending;
use eval::eval_ir::read;
use ir::Stmt;

use crate::lines::Quality;
use crate::look::{object, show, show_all, text, Watch};
use crate::run::{Seen, Walk, NEVER};

pub const HELP: &str = "\
Going on                          Going back
  next, n    the next line          back, b      the line before; undoes next and into
  into, i    into a call            back into    the line that ran before, in any call
  out, o     to the caller          back out     the line that made this call
  end        to the run's end       start        the run's first line
  goto N     to step N              undo         where you were before the last command

Looking (nothing you ask changes the run)
  print E, p E       what an expression gives here
  locals  output  list  where
  callers            each call's line, and its arguments as they are now

Asking the past
  when x changed     goes to the line that last changed a variable
  when x.f changed   the same for a field, by whatever name it was written
  who wrote x.f      the same question

Stopping
  break N            stop at line N           break if E    stop when E becomes true, in one call;
                                              it is asked where a line starts or ends
  run                on to the next break     run back      to the break before
  breaks             lists them               clear         forgets them

When a limit cut the run (`--fuel N`)
  more N             N more moves for each statement; the run goes on

Taking it with you
  save               this run as one line of text; `verne walk --paste LINE` goes on from it
  save short         a shorter line, which runs the program up to here again
  check              for a line from someone else: runs the program from its start, and says
                     whether it comes to this state
  page FILE          this walk as a web page, with a slider
  quit, q

An empty line repeats the last command.";

pub enum Break {
    Line(usize),
    When(String),
}

pub struct Session {
    pub walk: Walk,
    pub breaks: Vec<Break>,
    pub color: bool,
    /// The clocks where the person was.
    history: Vec<u64>,
    last: String,
    /// What the breaks' conditions said at the last break, and its clock.
    known: Option<(u64, Vec<(usize, u64, bool)>)>,
    /// Why a break stopped, if where it stands doesn't say.
    why: String,
    pub done: bool,
    /// What `page` wants written: a file's name and its text.
    pub to_write: Option<(String, String)>,
}

fn plural(n: usize, one: &str) -> String {
    if n == 1 { format!("1 {one}") } else { format!("{n} {one}s") }
}

impl Session {
    pub fn new(walk: Walk, color: bool) -> Session {
        Session { walk, breaks: Vec::new(), color, history: Vec::new(), last: String::new(), known: None, why: String::new(), done: false, to_write: None }
    }

    fn paint(&self, code: &str, s: &str) -> String {
        if self.color { format!("\x1b[{code}m{s}\x1b[0m") } else { s.to_string() }
    }

    // ---- Where we are

    pub fn source_line(&self, n: usize) -> String {
        match self.walk.program.src.split(|b| *b == b'\n').nth(n - 1) {
            Some(l) => text(l).trim_end().to_string(),
            None => String::new(),
        }
    }

    fn place(&self, i: usize) -> String {
        let line = match self.walk.line(i) {
            Some(l) => format!("line {l}"),
            None => "a line of its own".to_string(),
        };
        match self.walk.function(i) {
            Some(f) => format!("{line}, in {}", text(&f)),
            None => format!("{line}, at the top"),
        }
    }

    /// The activations that have a line, innermost first.
    fn chain(&self) -> Vec<usize> {
        (0..self.walk.now.acts.len()).rev().filter(|i| self.walk.line(*i).is_some()).collect()
    }

    /// What the call that has just come back was, and gave.
    pub fn returned(&mut self) -> Option<String> {
        let here = self.walk.now.clock;
        self.walk.go(here - 1);
        let mut told = None;
        if self.walk.now.ended.is_none() {
            let i = self.walk.now.acts.len() - 1;
            if let Some(Stmt::Ret(x)) = self.walk.next_statement() {
                let ci = self.walk.code(self.walk.now.state.code);
                if let (Outcome::Ok(v), Some(f)) = (read(ci, x, &self.walk.now.state.m), self.walk.function(i)) {
                    told = Some(format!("{} gave {}", text(&f), show(&v, self.walk.heap())));
                }
            }
        }
        self.walk.go(here);
        told
    }

    fn put_source(&self, line: usize, around: usize, out: &mut String) {
        let last = self.walk.program.src.split(|b| *b == b'\n').count();
        let from = if line > around { line - around } else { 1 };
        for n in from..=(line + around).min(last) {
            let s = self.source_line(n);
            if n == line {
                out.push_str(&self.paint("1", &format!("  > {n:>4}  {s}")));
            } else {
                out.push_str(&self.paint("2", &format!("    {n:>4}  {s}")));
            }
            out.push('\n');
        }
    }

    /// Names and values, one object under one number wherever it is seen.
    pub fn named(&self, names: Vec<(String, Value)>) -> Vec<(String, String, String)> {
        let mut first: Vec<(u32, String)> = Vec::new();
        let mut out = Vec::new();
        for (n, v) in names {
            let mut note = String::new();
            if let Value::Ref(_, c, _) = &v {
                match first.iter().find(|(d, _)| d == c) {
                    Some((_, other)) => note = format!("object {}, the same one as `{other}`", object(*c)),
                    None => {
                        note = format!("object {}", object(*c));
                        first.push((*c, n.clone()));
                    }
                }
            }
            out.push((n, show(&v, self.walk.heap()), note));
        }
        out
    }

    /// The names to show for the current call: its own, or at the top the globals.
    pub fn names_here(&self) -> (Vec<(String, Value)>, Vec<String>) {
        let i = self.walk.now.acts.len() - 1;
        let mut have = Vec::new();
        let mut lack = Vec::new();
        let locals = self.walk.locals(i);
        if self.walk.now.depth() == 0 {
            for (n, v) in self.walk.data() {
                let hidden = locals.iter().any(|l| l.name == n);
                have.push((if hidden { format!("{} (the global)", text(n)) } else { text(n) }, v.clone()));
            }
        }
        for l in locals {
            match l.value {
                Some(v) => have.push((text(&l.name), v)),
                None => lack.push(text(&l.name)),
            }
        }
        (have, lack)
    }

    fn put_names(&self, out: &mut String) {
        let (have, lack) = self.names_here();
        let rows = self.named(have);
        let wide = rows.iter().map(|r| r.0.chars().count()).max().unwrap_or(0);
        for (n, v, note) in rows {
            out.push_str(&format!("    {n:<wide$} = {v}"));
            if !note.is_empty() {
                out.push_str("   ");
                out.push_str(&self.paint(if note.contains("same") { "33" } else { "2" }, &note));
            }
            out.push('\n');
        }
        if !lack.is_empty() {
            out.push_str(&self.paint("2", &format!("    no value yet: {}", lack.join(", "))));
            out.push('\n');
        }
        if self.walk.scope_unknown(self.walk.now.acts.len() - 1) {
            out.push_str("    (Which names are in scope here isn't known. These are the ones there is only one of.)\n");
        }
    }

    pub fn show(&mut self) -> String {
        let mut out = String::new();
        if self.walk.now.ended.is_some() {
            out.push_str(&self.ending());
            return out;
        }
        let back = if self.walk.now.seen == Seen::Back { self.returned() } else { None };
        let chain = self.chain();
        let head = format!("step {}", self.walk.now.stops);
        out.push_str(&self.paint("36", &head));
        match chain.first() {
            None => out.push_str(", before the first line\n"),
            Some(i) => {
                if self.walk.now.seen == Seen::Quiet {
                    out.push_str(", in the middle of a step");
                }
                out.push_str(&format!(", {}", self.place(*i)));
                if chain.len() > 1 {
                    out.push_str(&format!(", called from {}", self.place(chain[1])));
                }
                if chain.len() > 2 {
                    out.push_str(&format!(" ({} calls deep)", chain.len() - 1));
                }
                out.push('\n');
                if self.walk.now.seen == Seen::Back {
                    out.push_str(&match back {
                        Some(b) => format!("  back in the middle of this line: {b}\n"),
                        None => "  back in the middle of this line\n".to_string(),
                    });
                }
                let line = self.walk.line(*i).unwrap();
                self.put_source(line, 1, &mut out);
                match self.walk.frame(*i).map_or(Quality::Full, |(c, _)| self.walk.quality(c)) {
                    Quality::Full => {}
                    Quality::Lines => out.push_str("    (Not known here: where every block ends, or every name's scope. In the middle of a step, the line may be a neighbour.)\n"),
                    Quality::Coarse => out.push_str("    (Which line of this statement runs isn't known. This is the one it begins on.)\n"),
                }
            }
        }
        self.put_names(&mut out);
        out
    }

    /// The end, in words.
    pub fn ending(&self) -> String {
        let how = match &self.walk.now.ended {
            Some(Ending::Ran(Outcome::Ok(_))) => "The run ended. `back` goes to its last line at the top, `back into` to its last line in any call.".to_string(),
            Some(Ending::RanOut) => format!("The run was cut: a statement used up its {} moves. `back` goes to its last line, and `more N` gives it N more.", self.walk.program.fuel),
            Some(_) => {
                let (r, _) = self.walk.report();
                format!("The run ended with an error. `back` goes to its last line.\n{}", indented(&text(&r)))
            }
            None => String::new(),
        };
        let printed = text(&self.walk.output(1));
        if printed.is_empty() {
            format!("{how}\nIt printed nothing.\n")
        } else {
            format!("{how}\nIt printed:\n{}", indented(&printed))
        }
    }

    // ---- Commands

    /// One line of input: what to show for it.
    pub fn answer(&mut self, input: &str) -> String {
        let line = input.trim().to_string();
        let line = if line.is_empty() { self.last.clone() } else { line };
        self.last = line.clone();
        let (word, rest) = match line.split_once(' ') {
            Some((w, r)) => (w, r.trim()),
            None => (&line[..], ""),
        };
        let here = self.walk.now.clock;
        let printed = self.walk.now.out_len;
        let mut told = String::new();
        let mut moved = true;
        match (word, rest) {
            ("next" | "n", "") => {
                self.walk.next();
            }
            ("into" | "i" | "step" | "s", "") => {
                self.walk.enter();
            }
            ("out" | "o", "") => {
                self.walk.out();
            }
            ("end", "") => self.walk.end(),
            ("start", "") => {
                self.walk.go_to_stop(1);
            }
            ("goto" | "g", n) => match n.parse::<u64>() {
                Ok(n) if n > 0 => self.walk.go_to_stop(n),
                _ => return "goto needs a step's number, from 1\n".to_string(),
            },
            ("back" | "b", "") => {
                if !self.walk.back() {
                    told = "This is the first line.\n".to_string();
                }
            }
            ("back" | "b", "into") | ("bi", "") => {
                if !self.walk.back_into() {
                    told = "This is the first line.\n".to_string();
                }
            }
            ("back" | "b", "out") | ("bo", "") => {
                if !self.walk.back_out() {
                    told = "Nothing called this: it is at the top.\n".to_string();
                }
            }
            ("undo" | "u", "") => match self.history.pop() {
                Some(c) => {
                    self.walk.go(c);
                    return self.show();
                }
                None => return "Nothing to undo.\n".to_string(),
            },
            ("when" | "who", q) => match self.question(q) {
                Ok(t) => told = t,
                Err(e) => return format!("{e}\n"),
            },
            ("break", q) => {
                return match self.new_break(q) {
                    Ok(b) => {
                        self.breaks.push(b);
                        self.known = None;
                        self.list_breaks()
                    }
                    Err(why) => format!("{why}\n"),
                };
            }
            ("breaks", "") => return self.list_breaks(),
            ("clear", "") => {
                self.breaks.clear();
                self.known = None;
                return "No breaks.\n".to_string();
            }
            ("run" | "r", "") => {
                told = if self.run_on() { self.why.clone() } else { "No break on the way: the run went to its end.\n".to_string() };
            }
            ("run" | "r", "back") => {
                if !self.run_back() {
                    told = "No break before this.\n".to_string();
                }
            }
            _ => moved = false,
        }
        if moved {
            if self.walk.now.clock != here {
                self.history.push(here);
            }
            // What the run printed on the way, unless the ending says it all.
            if self.walk.now.out_len > printed && self.walk.now.ended.is_none() {
                let mut b = Vec::new();
                for (_, x) in &self.walk.log[printed..self.walk.now.out_len] {
                    b.extend_from_slice(x);
                }
                told.push_str(&format!("  it printed:\n{}", indented(&text(&b))));
            }
            told.push_str(&self.show());
            return told;
        }
        match (word, rest) {
            ("print" | "p", e) if !e.is_empty() => self.print(e),
            ("locals" | "l", "") => {
                let mut out = String::new();
                self.put_names(&mut out);
                if out.is_empty() { "No names here.\n".to_string() } else { out }
            }
            ("callers" | "bt", "") => self.callers(),
            ("where" | "w", "") => self.show(),
            ("list", "") => {
                let mut out = String::new();
                match self.chain().first() {
                    Some(i) => self.put_source(self.walk.line(*i).unwrap(), 6, &mut out),
                    None => out.push_str("No line here.\n"),
                }
                out
            }
            ("output", "") => {
                let b = text(&self.walk.output(1));
                if b.is_empty() { "Nothing yet.\n".to_string() } else { indented(&b) }
            }
            ("more", n) => match n.parse::<u64>() {
                Ok(n) if n <= u64::MAX - self.walk.program.fuel => {
                    let went = self.walk.more(n);
                    let all = self.walk.program.fuel;
                    let mut out = format!("Each top-level statement now has {all} moves.\n");
                    if went {
                        out.push_str("The run stands where the limit cut it, and can go on.\n");
                        out.push_str(&self.show());
                    }
                    out
                }
                _ => "more needs a number of moves\n".to_string(),
            },
            ("save", "") => format!("{}\n", self.walk.save()),
            ("save", "short") => format!("{}\n", self.walk.save_short()),
            ("check", "") => if self.walk.reached() {
                "The program comes to this very state: every value, and all that it printed.\n".to_string()
            } else {
                "The program does NOT come to this state. Somebody changed it, or another version of Verne wrote it.\n".to_string()
            },
            ("page", f) if !f.is_empty() => {
                let page = crate::page::page(self, "");
                match page {
                    Ok(p) => {
                        self.to_write = Some((f.to_string(), p));
                        String::new()
                    }
                    Err(e) => format!("{e}\n"),
                }
            }
            ("help" | "h" | "?", _) => format!("{HELP}\n"),
            ("quit" | "q" | "exit", "") => {
                self.done = true;
                String::new()
            }
            ("", _) => String::new(),
            _ => format!("I don't know `{line}`. `help` lists the commands.\n"),
        }
    }

    fn print(&mut self, e: &str) -> String {
        match self.walk.ask(e) {
            Ok((v, p, out)) => {
                let mut s = indented(&text(&out));
                s.push_str(&format!("    {}", show_all(&v, &p.heap)));
                if let Value::Ref(_, c, _) = &v {
                    s.push_str(&format!("   object {}", object(*c)));
                }
                s.push('\n');
                s
            }
            Err(why) => format!("    {why}\n"),
        }
    }

    fn callers(&self) -> String {
        let mut out = String::new();
        for i in self.chain() {
            let args: Vec<(String, Value)> = self.walk.arguments(i);
            let args: Vec<String> = args.iter().map(|(n, v)| format!("{n} = {}", show(v, self.walk.heap()))).collect();
            let line = self.walk.line(i).unwrap();
            match self.walk.function(i) {
                Some(f) => out.push_str(&format!("  line {line:>4}  {}({})\n", text(&f), args.join(", "))),
                None => out.push_str(&format!("  line {line:>4}  the top\n")),
            }
        }
        out
    }

    // ---- The past

    /// `x changed`, `wrote x.f`, or just `x`.
    pub fn question(&mut self, q: &str) -> Result<String, String> {
        let q = q.strip_prefix("wrote ").or(q.strip_prefix("changed ")).unwrap_or(q);
        let q = q.strip_suffix(" changed").unwrap_or(q).trim();
        if q.is_empty() {
            return Err("when what changed? Give a variable, or a field: `when x.f changed`".to_string());
        }
        let here = self.walk.now.clock;
        if self.walk.now.ended.is_some() {
            // The end has no calls. The names are those of the last line, or of where it was cut; the change may be
            // that line's own.
            self.walk.back_into();
        }
        let found = self.walk.watch(q);
        self.walk.go(here);
        let (w, watched) = found?;
        let mut what = match &w {
            Watch::Field(c, _) => format!("`{watched}` (a field of object {})", c + 1),
            _ => format!("`{watched}`"),
        };
        if watched != q {
            what = format!("What `{watched}` holds can't change inside, so `{q}` changes when it does. {what}");
        }
        match self.walk.last_change(&w) {
            None => {
                let v = self.walk.seen(&w).map(|v| show(v, self.walk.heap()));
                Err(match v {
                    Some(v) => format!("{what} is {v}, and nothing changed it before this."),
                    None => format!("{what} got no value before this."),
                })
            }
            Some((at, old, new)) => {
                self.walk.go(at);
                let now = new.map(|v| show(&v, self.walk.heap()));
                let deep = self.walk.now.depth();
                let over = self.walk.now.ended.is_some();
                self.walk.go(at - 1);
                let was = old.map(|v| show(&v, self.walk.heap()));
                // A call that comes back stores its value in the caller's name.
                let writer = self.chain().into_iter().find(|i| over || *i <= deep);
                let how = match (was, now) {
                    (None, Some(n)) => format!("got the value {n}"),
                    (Some(o), Some(n)) if o == n => format!("became another {n}"),
                    (Some(o), Some(n)) => format!("went from {o} to {n}"),
                    (_, None) => "lost its value, since its block began again".to_string(),
                };
                let Some(i) = writer else { return Ok(format!("{what} {how}, before the first line.\n")) };
                let place = self.place(i);
                let since = self.walk.now.acts[i].since;
                self.walk.go(since);
                let there = if self.walk.now.seen == Seen::Line { "Here is that line, about to run:" } else { "Here is the run at that line:" };
                Ok(format!("{what} {how}, on {place}. {there}\n"))
            }
        }
    }

    // ---- Breaks

    fn list_breaks(&self) -> String {
        if self.breaks.is_empty() {
            return "No breaks.\n".to_string();
        }
        let list: Vec<String> = self
            .breaks
            .iter()
            .map(|b| match b {
                Break::Line(n) => format!("line {n}"),
                Break::When(e) => format!("when {e}"),
            })
            .collect();
        format!("{}: {}. `run` goes on to the next, `run back` to the one before.\n", plural(list.len(), "break"), list.join("; "))
    }

    /// Asks each condition with the names of line `mark` of the current call. Whether one that was false in this
    /// call, or not asked yet, is true now. Where it has no value, it is as it was.
    fn ask_breaks(&self, mark: u32, known: &mut Vec<(usize, u64, bool)>) -> bool {
        let mut hit = false;
        for (i, b) in self.breaks.iter().enumerate() {
            let Break::When(e) = b else { continue };
            let Some(now) = self.walk.truth(e, mark) else { continue };
            // A condition on globals alone is the same one in every call.
            let locals = self.walk.locals_at(self.walk.now.acts.len() - 1, mark);
            let own = crate::look::words(e).iter().any(|w| locals.iter().any(|l| l.name == *w));
            let call = if own { self.walk.now.act().born } else { NEVER };
            match known.iter_mut().find(|k| k.0 == i && k.1 == call) {
                Some(k) => {
                    hit = hit || (now && !k.2);
                    k.2 = now;
                }
                None => {
                    hit = hit || now;
                    known.push((i, call, now));
                }
            }
        }
        hit
    }

    /// One step with the breaks watched: a line where it starts, a condition where a line starts or ends. True if
    /// the run stands at a break now.
    fn watched_step(&mut self, known: &mut Vec<(usize, u64, bool)>) -> bool {
        let was = *self.walk.now.act();
        let begun = self.walk.now.begun;
        let seen = self.walk.step();
        let now = *self.walk.now.act();
        let mut hit = false;
        self.why.clear();
        let conditions = self.breaks.iter().any(|b| matches!(b, Break::When(_)));
        if conditions && seen != Seen::End {
            let moved = now.mark != was.mark || now.last != was.last || now.since != was.since;
            if now.born == was.born && begun == self.walk.now.begun && moved && was.mark > 0 {
                // What the line that has just ended did, by its own names.
                hit = self.ask_breaks(was.mark, known);
                if hit {
                    let i = self.walk.now.acts.len() - 1;
                    let code = self.walk.now.state.code;
                    let ended = self.walk.table(code).marks.get(was.mark as usize - 1).map_or(0, |m| m.line);
                    if self.walk.line(i) != Some(ended) {
                        self.why = format!("A condition became true as line {ended} ended.\n");
                    }
                }
            }
            if moved || now.born != was.born || seen != Seen::Quiet {
                hit = self.ask_breaks(now.mark, known) || hit;
            }
            // And before a call's names go away.
            if matches!(self.walk.next_statement(), Some(Stmt::Ret(_))) && !self.walk.now.pending {
                hit = self.ask_breaks(now.mark, known) || hit;
            }
        } else if conditions {
            hit = self.ask_breaks(0, known);
        }
        if seen == Seen::Line {
            let line = self.walk.line(self.walk.now.acts.len() - 1);
            hit = hit || self.breaks.iter().any(|b| matches!(b, Break::Line(n) if Some(*n) == line));
        }
        hit
    }

    /// Goes from the start to `clock` with the breaks watched. Gives the last break before it, and what the
    /// conditions said.
    fn replay_breaks(&mut self, clock: u64) -> (Option<u64>, Vec<(usize, u64, bool)>) {
        let mut known = Vec::new();
        let mut last = None;
        self.walk.take_up(0);
        let mut hit = self.ask_breaks(self.walk.now.act().mark, &mut known);
        let line = self.walk.line(self.walk.now.acts.len() - 1);
        hit = hit || self.walk.now.seen == Seen::Line && self.breaks.iter().any(|b| matches!(b, Break::Line(n) if Some(*n) == line));
        while self.walk.now.clock < clock {
            if hit {
                last = Some(self.walk.now.clock);
            }
            hit = self.watched_step(&mut known);
        }
        (last, known)
    }

    pub fn run_on(&mut self) -> bool {
        let here = self.walk.now.clock;
        let mut known = match self.known.take() {
            Some((c, k)) if c == here => k,
            // What the conditions said so far decides whether one becomes true, so the run is watched up to here.
            _ if self.breaks.iter().any(|b| matches!(b, Break::When(_))) => self.replay_breaks(here).1,
            _ => Vec::new(),
        };
        while self.walk.now.ended.is_none() {
            if self.watched_step(&mut known) {
                self.known = Some((self.walk.now.clock, known));
                return true;
            }
        }
        false
    }

    pub fn run_back(&mut self) -> bool {
        let here = self.walk.now.clock;
        let (last, _) = self.replay_breaks(here);
        self.walk.go(last.unwrap_or(here));
        last.is_some()
    }

    /// The line that `break N` or `break if E` asks for, or what is wrong with it.
    fn new_break(&self, q: &str) -> Result<Break, String> {
        if let Some(e) = q.strip_prefix("if ") {
            return match self.walk.ask(e) {
                Err(why) if why == crate::look::NOT_JULIA || why == crate::look::NOT_ONE => Err(why),
                Ok((Value::Bool(_), _, _)) | Err(_) => Ok(Break::When(e.trim().to_string())),
                Ok((v, _, _)) => Err(format!("that is {} here, and not true or false", show(&v, self.walk.heap()))),
            };
        }
        let n = self.walk.program.lines();
        match q.parse::<usize>() {
            Ok(k) if k >= 1 && k <= n => Ok(Break::Line(k)),
            Ok(_) => Err(format!("the program has lines 1 to {n}")),
            Err(_) => Err("break needs a line's number, or `if` and an expression".to_string()),
        }
    }
}

pub fn indented(s: &str) -> String {
    let mut out = String::new();
    for l in s.lines() {
        out.push_str("    ");
        out.push_str(l);
        out.push('\n');
    }
    out
}
