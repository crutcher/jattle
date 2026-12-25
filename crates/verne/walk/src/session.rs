//! What a person types, and what they see.

use base::values::{Outcome, Value};
use cli::Ending;
use eval::eval_ir::read;
use ir::Stmt;

use crate::look::{object, show, text, Watch};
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
  locals  callers  output  list  where

Asking the past
  when x changed     goes to the line that last changed a variable
  when x.f changed   the same for a field, by whatever name it was written
  who wrote x.f      the same question

Stopping
  break N            stop at line N           break if E    stop when E becomes true
  run                on to the next break     run back      to the break before
  breaks             lists them               clear         forgets them

When a limit cut the run (`--fuel N`)
  more N             N more moves for each statement; the run goes on

Taking it with you
  save               this run as one line of text; `verne walk --paste LINE` goes on from it
  save short         a shorter line, which runs the program up to here again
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
    pub done: bool,
    /// What `page` wants written: a file's name and its text.
    pub to_write: Option<(String, String)>,
}

fn plural(n: usize, one: &str) -> String {
    if n == 1 { format!("1 {one}") } else { format!("{n} {one}s") }
}

impl Session {
    pub fn new(walk: Walk, color: bool) -> Session {
        Session { walk, breaks: Vec::new(), color, history: Vec::new(), last: String::new(), done: false, to_write: None }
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
        for l in self.walk.locals(i) {
            match l.value {
                Some(v) => have.push((text(&l.name), v)),
                None => lack.push(text(&l.name)),
            }
        }
        if self.walk.now.depth() == 0 {
            for (n, v) in self.walk.data() {
                have.push((text(n), v.clone()));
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
                self.breaks.push(match q.strip_prefix("if ") {
                    Some(e) => Break::When(e.trim().to_string()),
                    None => match q.parse::<usize>() {
                        Ok(n) => Break::Line(n),
                        Err(_) => return "break needs a line's number, or `if` and an expression\n".to_string(),
                    },
                });
                return self.list_breaks();
            }
            ("breaks", "") => return self.list_breaks(),
            ("clear", "") => {
                self.breaks.clear();
                return "No breaks.\n".to_string();
            }
            ("run" | "r", "") => {
                if !self.run_on() {
                    told = "No break on the way.\n".to_string();
                }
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
                s.push_str(&format!("    {}", show(&v, &p.heap)));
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
            let args: Vec<(String, Value)> = {
                let locals = self.walk.locals(i);
                self.walk.arguments(i).iter().filter_map(|k| locals.iter().find(|l| l.slot == *k)).filter_map(|l| l.value.clone().map(|v| (text(&l.name), v))).collect()
            };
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
    fn question(&mut self, q: &str) -> Result<String, String> {
        let q = q.strip_prefix("wrote ").or(q.strip_prefix("changed ")).unwrap_or(q);
        let q = q.strip_suffix(" changed").unwrap_or(q).trim();
        if q.is_empty() {
            return Err("when what changed? Give a variable, or a field: `when x.f changed`".to_string());
        }
        if self.walk.now.ended.is_some() {
            // The end has no locals. The last line has.
            self.walk.back_into();
        }
        let w = self.walk.watch(q)?;
        let what = match &w {
            Watch::Field(c, _) => format!("`{q}` (a field of object {})", c + 1),
            _ => format!("`{q}`"),
        };
        match self.walk.last_change(&w) {
            None => {
                let v = self.walk.seen(&w).map(|v| show(v, self.walk.heap()));
                Err(match v {
                    Some(v) => format!("{what} is {v}, and nothing changed it before this."),
                    None => format!("{what} has no value here."),
                })
            }
            Some((at, old, new)) => {
                self.walk.go(at - 1);
                let heap_was = old.map(|v| show(&v, self.walk.heap()));
                let place = match self.chain().first() {
                    Some(i) => self.place(*i),
                    None => "the program's start".to_string(),
                };
                let start = self.chain().first().map(|i| self.walk.now.acts[*i].last);
                self.walk.go(at);
                let now = new.map(|v| show(&v, self.walk.heap()));
                if let Some(c) = start {
                    if c != NEVER {
                        self.walk.go(c);
                    }
                }
                let how = match (heap_was, now) {
                    (None, Some(n)) => format!("got its first value, {n}"),
                    (Some(o), Some(n)) if o == n => format!("became another {n}"),
                    (Some(o), Some(n)) => format!("went from {o} to {n}"),
                    (_, None) => "lost its value".to_string(),
                };
                Ok(format!("{what} {how}, on {place}. Here is that line, about to run:\n"))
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

    /// What each break says here: a line's, whether it is this one; a condition's, whether it holds.
    fn says(&self) -> Vec<bool> {
        self.breaks
            .iter()
            .map(|b| match b {
                Break::Line(n) => self.walk.now.seen == Seen::Line && self.walk.line(self.walk.now.acts.len() - 1) == Some(*n),
                Break::When(e) => self.walk.holds(e),
            })
            .collect()
    }

    /// Whether a break stops here, after a stop where they said `before`: a condition stops when it becomes true.
    fn hits(&self, before: &[bool], now: &[bool]) -> bool {
        (0..self.breaks.len()).any(|i| {
            now[i]
                && match self.breaks[i] {
                    Break::Line(_) => true,
                    Break::When(_) => !before[i],
                }
        })
    }

    fn run_on(&mut self) -> bool {
        let mut was = self.says();
        loop {
            if self.walk.enter() == Seen::End {
                return false;
            }
            let now = self.says();
            if self.hits(&was, &now) {
                return true;
            }
            was = now;
        }
    }

    fn run_back(&mut self) -> bool {
        let here = self.walk.now.clock;
        let clocks: Vec<u64> = self.walk.kept_clocks().into_iter().filter(|c| *c < here).collect();
        let mut end = here;
        for i in (0..clocks.len()).rev() {
            self.walk.take_up(i);
            // From the stop before, since a condition is asked at stops.
            if i > 0 && self.walk.now.this_stop != NEVER {
                self.walk.go(self.walk.now.this_stop);
            }
            let mut was = self.says();
            let mut found = if i == 0 && self.walk.now.seen == Seen::Line && self.hits(&vec![false; was.len()], &was) { Some(self.walk.now.clock) } else { None };
            while self.walk.now.clock < end {
                let seen = self.walk.step();
                // A stop at the segment's end belongs to it, but for the place we started from.
                if seen == Seen::Quiet || seen == Seen::End || self.walk.now.clock >= here {
                    continue;
                }
                let now = self.says();
                if self.hits(&was, &now) {
                    found = Some(self.walk.now.clock);
                }
                was = now;
            }
            if let Some(c) = found {
                self.walk.go(c);
                return true;
            }
            end = clocks[i];
        }
        self.walk.go(here);
        false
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
