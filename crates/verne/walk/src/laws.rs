//! The walker's laws, tried on programs at random points; and how long going back takes.

use std::time::Instant;

use cli::session::{open as open_session, step as step_session, Effect};
use cli::Ending;
use base::values::Outcome;

use crate::lines::Quality;
use crate::look::Watch;
use crate::run::{Seen, Walk};
use crate::text::moment;
use crate::session::{Break, Session};

struct Dice(u64);

impl Dice {
    /// A number below `n`.
    fn below(&mut self, n: u64) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        if n == 0 { 0 } else { self.0.wrapping_mul(0x2545_f491_4f6c_dd1d) % n }
    }
}

/// All that a run did: its writes joined by descriptor changes, its report, its status.
type Done = (Vec<(u32, Vec<u8>)>, u8);

fn join(writes: &[(u32, Vec<u8>)]) -> Vec<(u32, Vec<u8>)> {
    let mut out: Vec<(u32, Vec<u8>)> = Vec::new();
    for (f, b) in writes {
        if b.is_empty() {
            continue;
        }
        match out.last_mut() {
            Some((g, all)) if g == f => all.extend_from_slice(b),
            _ => out.push((*f, b.clone())),
        }
    }
    out
}

fn done(w: &Walk) -> Done {
    let mut all = w.log[..w.now.out_len].to_vec();
    let (err, code) = w.report();
    all.push((2, err));
    (join(&all), code)
}

/// What `verne --machine FILE` does, by its own session.
fn real(name: &str, src: &[u8]) -> Done {
    let args = vec![b"verne".to_vec(), b"--machine".to_vec(), format!("/{name}").into_bytes()];
    let mut stage = Some(open_session(&args, &None, &[], &Some(src.to_vec())));
    let mut all = Vec::new();
    let mut code = 0;
    while let Some(s) = stage {
        let (effects, rest) = step_session(65536, s);
        stage = rest;
        for e in effects {
            match e {
                Effect::Write(f, b) => all.push((f, b)),
                Effect::Exit(c) => code = c,
            }
        }
    }
    (join(&all), code)
}

const LAWS: [&str; 20] = [
    "the walker's run does what `verne --machine` does",
    "a run that was walked about in ends as one that wasn't",
    "back after next is where you were",
    "back after into is where you were",
    "back into, then into to the next line, is where you were",
    "going back to a place gives the state that a new run has there",
    "asking for a value changes nothing",
    "a saved run, pasted, is the same moment",
    "and it goes on to the same end",
    "and it walks back as the first one does",
    "`when x changed` finds the last change",
    "what a run printed when a limit cut it is a beginning of what it prints without the limit",
    "a run that a limit cut, given more, goes on as one that had more from the start",
    "`print x` before `println(\"@\", x)` gives what the program then prints, or it throws",
    "the line that `when x changed` names has x in it, or is in the block that gives x its value, or made x an argument",
    "`run back` finds the breaks that `run` found, the last first",
    "any session of commands leaves the run as it was",
    "a saved line with one letter changed is refused, or is the same moment",
    "a call comes back to the line that made it, with that line's names",
    "`check` says yes to a saved moment, and no to one with a move less left, or with other output",
];

struct Tally {
    tried: [u64; LAWS.len()],
    broken: [u64; LAWS.len()],
    lengths: Vec<(usize, usize, usize)>,
    /// Points left out, since the state there is too big to write down thousands of times.
    skipped: u64,
}

impl Tally {
    fn hold(&mut self, law: usize, name: &str, at: u64, holds: bool) {
        self.tried[law] += 1;
        if !holds {
            self.broken[law] += 1;
            if self.broken[law] <= 5 {
                println!("BROKEN in {name} at clock {at}: {}", LAWS[law]);
            }
        }
    }
}

/// The code that a moment runs.
fn codes(w: &Walk) -> Vec<ir::CodeInfo> {
    let n = w.now.bodies.as_ref().map_or(0, |b| b.len());
    w.lowered[..w.now.begun].iter().map(|l| l.ci.clone()).chain(w.all_bodies[..n].iter().cloned()).collect()
}

fn same_codes(a: &[ir::CodeInfo], b: &[ir::CodeInfo]) -> bool {
    a.len() == b.len()
        && a.iter().zip(b).all(|(x, y)| {
            x.code == y.code && x.slotnames == y.slotnames && x.nargs == y.nargs && x.isva == y.isva && x.site == y.site
        })
}

/// Whether the line here is in a block whose value `x` gets: a line above, less indented, starts with `x =`.
fn gives(s: &Session, x: &str) -> bool {
    let deep = |l: &str| l.len() - l.trim_start().len();
    let Some(n) = s.walk.line(s.walk.now.acts.len() - 1) else { return false };
    let mut least = deep(&s.source_line(n));
    for k in (1..n).rev() {
        let l = s.source_line(k);
        if !l.trim().is_empty() && deep(&l) < least {
            least = deep(&l);
            if l.trim_start().starts_with(&format!("{x} = ")) {
                return true;
            }
        }
    }
    false
}

fn has_word(line: &str, x: &str) -> bool {
    line.split(|c: char| !(c.is_alphanumeric() || c == '_' || c == '!')).any(|w| w == x)
}

/// 13 to 16: what a session says, against what the program does.
fn talk(path: &str, name: &str, dice: &mut Dice, t: &mut Tally, end: &Done, fuel: u64) -> Result<(), String> {
    let mut s = Session::new(crate::open(path, fuel)?, false);
    // Every line that prints a name after an `@`, up to some hundreds.
    let mut tried = 0;
    let mut returns = 0;
    while s.walk.now.ended.is_none() && tried < 300 {
        if s.walk.now.seen == Seen::Line {
            let l = s.source_line(s.walk.line(s.walk.now.acts.len() - 1).unwrap_or(1));
            if let Some(x) = l.trim().strip_prefix("println(\"@\", ").and_then(|r| r.strip_suffix(')')) {
                tried += 1;
                let at = s.walk.now.clock;
                let said = s.walk.ask(x).map(|(v, p, _)| crate::look::show_all(&v, &p.heap));
                let before = s.walk.now.out_len;
                s.walk.next();
                let mut printed = Vec::new();
                for (_, b) in &s.walk.log[before..s.walk.now.out_len] {
                    printed.extend_from_slice(b);
                }
                let printed = String::from_utf8_lossy(&printed).into_owned();
                let holds = match said {
                    Ok(v) => printed == format!("@{v}\n"),
                    Err(_) => printed.is_empty() && threw(&s.walk),
                };
                t.hold(13, name, at, holds);
                // And who gave it that value.
                s.walk.go(at);
                if x.chars().all(|c| c.is_alphanumeric()) {
                    if let Ok((w @ Watch::Slot(born, _), _)) = s.walk.watch(x) {
                        if let Some((c, _, _)) = s.walk.last_change(&w) {
                            let told = s.question(x);
                            let line = s.walk.line(s.walk.now.acts.len() - 1).map(|n| s.source_line(n)).unwrap_or_default();
                            t.hold(14, name, at, told.is_ok() && (c == born || has_word(&line, x) || gives(&s, x)));
                        }
                    }
                }
                s.walk.go(at);
            }
        }
        s.walk.enter();
        // A return, and the move before it, when the callers still wait on their lines.
        if s.walk.now.seen == Seen::Back && returns < 100 {
            returns += 1;
            let at = s.walk.now.clock;
            let i = s.walk.now.acts.len() - 1;
            let here = (s.walk.line(i), s.walk.locals(i).iter().map(|l| l.slot).collect::<Vec<usize>>());
            s.walk.go(at - 1);
            let waits = (s.walk.line(i), s.walk.locals(i).iter().map(|l| l.slot).collect::<Vec<usize>>());
            t.hold(18, name, at, here == waits && s.walk.now.acts.len() > i + 1);
            s.walk.go(at);
        }
    }
    // Two breaks, there and back.
    s.breaks.push(Break::Line(1 + dice.below(s.walk.program.lines() as u64) as usize));
    let x = ["p == 1", "x > 3", "n == 1", "b1.v > 2", "i == 2", "g9.w.v > 5"][dice.below(6) as usize];
    s.breaks.push(Break::When(x.to_string()));
    s.walk.end();
    if s.walk.now.moves < 3000 {
        s.walk.go(0);
        let mut there = Vec::new();
        while s.run_on() {
            there.push(s.walk.now.clock);
        }
        let mut back = Vec::new();
        while s.run_back() {
            back.push(s.walk.now.clock);
        }
        // A break at the very start is met only on the way back.
        back.retain(|c| *c > 0);
        back.reverse();
        t.hold(15, name, 0, there == back);
    }
    // Commands at random.
    const SAY: [&str; 16] = [
        "next", "into", "out", "back", "back into", "back out", "undo", "goto 3", "run", "run back", "when x changed", "who wrote b1.v", "print x = 4", "callers", "start", "locals",
    ];
    if s.walk.now.moves < 3000 {
        for _ in 0..12 {
            s.answer(SAY[dice.below(SAY.len() as u64) as usize]);
        }
        s.answer("end");
        t.hold(16, name, 0, done(&s.walk) == *end);
    }
    Ok(())
}

fn threw(w: &Walk) -> bool {
    matches!(w.now.ended, Some(Ending::Ran(Outcome::Thrown(_)) | Ending::RanOut))
}

/// A copy of the walk's whole situation isn't kept: each law goes to its place again, from the kept states.
fn one(path: &str, dice: &mut Dice, t: &mut Tally, quality: &mut [u64; 3], fuel: u64, points: u64) -> Result<(), String> {
    let name = path.rsplit('/').next().unwrap_or(path);
    let src = match std::fs::read(path) {
        Ok(s) => s,
        Err(e) => return Err(format!("{path}: {e}")),
    };
    let new = || crate::open(path, fuel);
    // The report names the file as the session shows it.
    let mut w = Walk::new(crate::run::Program::new(src.clone(), format!("/{name}").into_bytes(), format!("/{name}").into_bytes(), fuel));
    w.end();
    if fuel == limits::cli().fuel {
        t.hold(0, name, 0, done(&w) == real(name, &src));
    }
    let mut w = new()?;
    w.end();
    let end = done(&w);
    let last = w.now.clock;
    for (i, l) in w.lowered.iter().enumerate() {
        if l.quality != Quality::Full {
            println!("{name}: lines without scopes at line {}", cli::lines::line_at(&src, crate::lines::start_of(&w.program.stmts[i].0)));
        }
        quality[match l.quality {
            Quality::Full => 0,
            Quality::Lines => 1,
            Quality::Coarse => 2,
        }] += 1;
    }
    // A big state takes long to write down.
    let heavy = |w: &Walk| w.now.state.callers.len() + w.now.state.m.process.heap.len() > 2000;
    for _ in 0..points {
        let c = dice.below(last + 1);
        w.go(c);
        if heavy(&w) {
            t.skipped += 1;
            continue;
        }
        let here = moment(&w);

        // 5: a new run, that keeps no state.
        let mut fresh = new()?;
        fresh.gap = 1 << 60;
        fresh.go(c);
        t.hold(5, name, c, moment(&fresh) == here);

        // 2 and 3, at a line's start.
        if w.now.ended.is_none() {
            let mut at = c;
            if w.now.seen != Seen::Line {
                let mut seen = w.enter();
                while seen == Seen::Back {
                    seen = w.enter();
                }
                at = w.now.clock;
            }
            if w.now.seen == Seen::Line && !heavy(&w) {
                let line = moment(&w);
                w.next();
                if !threw(&w) {
                    w.back();
                    t.hold(2, name, at, moment(&w) == line);
                }
                w.go(at);
                w.enter();
                if !threw(&w) {
                    w.back();
                    t.hold(3, name, at, moment(&w) == line);
                }
                w.go(at);
                if w.back_into() {
                    while w.enter() == Seen::Back {}
                    t.hold(4, name, at, moment(&w) == line);
                }
                // 6 and 10, with this call's names.
                w.go(at);
                let locals = w.locals(w.now.acts.len() - 1);
                if !locals.is_empty() {
                    let l = &locals[dice.below(locals.len() as u64) as usize];
                    let x = String::from_utf8_lossy(&l.name).into_owned();
                    let _ = w.ask(&x);
                    let _ = w.ask(&format!("{x} = ({x}, 1)"));
                    t.hold(6, name, at, moment(&w) == line);
                    if let Ok((watch, _)) = w.watch(&x) {
                        let found = w.last_change(&watch).map(|f| f.0);
                        t.hold(10, name, at, moment(&w) == line && found == plainly(&mut new()?, &watch, at));
                    }
                }
                let globals: Vec<Vec<u8>> = w.data().iter().map(|g| g.0.to_vec()).collect();
                if !globals.is_empty() {
                    let watch = Watch::Global(globals[dice.below(globals.len() as u64) as usize].clone());
                    let found = w.last_change(&watch).map(|f| f.0);
                    t.hold(10, name, at, moment(&w) == line && found == plainly(&mut new()?, &watch, at));
                }
                let cells = w.heap().len() as u64;
                if cells > 0 {
                    let i = dice.below(cells) as usize;
                    let n = w.heap()[i].fields.len() as u64;
                    if n > 0 {
                        let watch = Watch::Field(i, dice.below(n) as usize);
                        let found = w.last_change(&watch).map(|f| f.0);
                        t.hold(10, name, at, moment(&w) == line && found == plainly(&mut new()?, &watch, at));
                    }
                }
            }
        }

        // 7 to 9, by both lines.
        w.go(c);
        let long = w.save();
        let short = w.save_short();
        t.lengths.push((src.len(), long.len(), short.len()));
        for line in [long, short] {
            let i = dice.below(line.len() as u64) as usize;
            let other = b"ABxyz019-_"[dice.below(10) as usize] as char;
            let hurt: String = line.chars().enumerate().map(|(j, c)| if j == i { other } else { c }).collect();
            t.hold(17, name, c, Walk::paste(&hurt).map_or(true, |p| moment(&p) == here));
            match Walk::paste(&line) {
                Err(e) => {
                    println!("{name} at clock {c}: {e}");
                    t.hold(7, name, c, false);
                }
                Ok(mut p) => {
                    if dice.below(3) == 0 {
                        t.hold(19, name, c, p.reached());
                        if p.now.state.fuel > 0 && p.now.ended.is_none() {
                            p.now.state.fuel -= 1;
                            t.hold(19, name, c, !p.reached());
                            p.now.state.fuel += 1;
                        }
                        if let Some(o) = p.log[..p.now.out_len].last_mut().filter(|o| !o.1.is_empty()) {
                            o.1[0] ^= 1;
                            let caught = !p.reached();
                            p.log[p.now.out_len - 1].1[0] ^= 1;
                            t.hold(19, name, c, caught);
                        }
                    }
                    t.hold(7, name, c, moment(&p) == here && p.log[..] == w.log[..w.now.out_len] && same_codes(&codes(&p), &codes(&w)));
                    let mut q = w.now.clock;
                    if p.back() {
                        w.back();
                        q = w.now.clock;
                    }
                    t.hold(9, name, c, moment(&p) == moment(&w));
                    w.go(c);
                    p.go(c.max(q));
                    p.end();
                    t.hold(8, name, c, done(&p) == end);
                }
            }
        }
    }
    // 11 and 12: a limit somewhere in the run, met or not. The cut run is walked about in before it gets more.
    for _ in 0..points {
        let cut = 1 + dice.below(last + 1);
        if cut >= fuel {
            continue;
        }
        let mut w = crate::open(path, cut)?;
        w.end();
        let what = |w: &Walk| join(&w.log[..w.now.out_len]).into_iter().fold(Vec::new(), |mut a, (_, b)| {
            a.extend(b);
            a
        });
        if !matches!(w.now.ended, Some(Ending::RanOut)) || heavy(&w) {
            continue;
        }
        let mut free = new()?;
        free.end();
        t.hold(11, name, cut, what(&free).starts_with(&what(&w)));
        for _ in 0..dice.below(4) {
            w.back_into();
        }
        w.end();
        let more = 1 + dice.below(2 * last);
        w.more(more);
        w.end();
        let mut had = crate::open(path, cut + more)?;
        had.end();
        t.hold(12, name, cut, done(&w) == done(&had) && moment(&w) == moment(&had));
    }
    talk(path, name, dice, t, &end, fuel)?;
    // 1: a drunk walk, then on to the end.
    let mut w = new()?;
    for _ in 0..3 * points {
        match dice.below(8) {
            0 | 1 => drop(w.next()),
            2 | 3 => drop(w.enter()),
            4 => drop(w.out()),
            5 => drop(w.back()),
            6 => drop(w.back_into()),
            _ => w.go(dice.below(last + 1)),
        }
    }
    w.end();
    t.hold(1, name, last, done(&w) == end && w.now.clock == last);
    Ok(())
}

/// The last change of a watch before a place, by looking at every step from the start.
fn plainly(w: &mut Walk, watch: &Watch, at: u64) -> Option<u64> {
    w.gap = 1 << 60;
    let mut was = w.seen(watch).cloned();
    let mut found = None;
    while w.now.clock < at {
        w.step();
        if w.there(watch) && !crate::look::same(w.seen(watch), was.as_ref()) {
            was = w.seen(watch).cloned();
            found = Some(w.now.clock);
        }
    }
    found
}

pub fn laws(seed: u64, points: u64, files: &[&str], fuel: u64) -> u8 {
    let mut dice = Dice(seed.wrapping_mul(0x9e37_79b9_7f4a_7c15) | 1);
    let mut t = Tally { tried: [0; LAWS.len()], broken: [0; LAWS.len()], lengths: Vec::new(), skipped: 0 };
    let mut quality = [0; 3];
    let mut programs = 0;
    for f in files {
        match one(f, &mut dice, &mut t, &mut quality, fuel, points) {
            Ok(()) => programs += 1,
            Err(e) => println!("{e}"),
        }
    }
    println!("programs {programs}, points left out {}", t.skipped);
    for i in 0..LAWS.len() {
        println!("tried {} broken {} | {}", t.tried[i], t.broken[i], LAWS[i]);
    }
    println!("statements: lines and scopes {}, lines {}, coarse {}", quality[0], quality[1], quality[2]);
    let n = t.lengths.len().max(1);
    let sum = t.lengths.iter().fold((0, 0, 0), |a, b| (a.0 + b.0, a.1 + b.1, a.2 + b.2));
    println!("mean lengths: source {}, state line {}, moment line {}", sum.0 / n, sum.1 / n, sum.2 / n);
    if t.broken.iter().all(|b| *b == 0) { 0 } else { 1 }
}

/// How long `back` takes at the end of a run, with kept states and by a run from the start.
pub fn time(mut w: Walk) -> u8 {
    let ms = |t: Instant| t.elapsed().as_secs_f64() * 1000.0;
    let t = Instant::now();
    w.end();
    println!("the run: {:.1} ms, {} moves, {} steps, {} states kept", ms(t), w.now.moves, w.now.stops, w.kept_clocks().len());
    let last = w.now.clock;
    let t = Instant::now();
    w.back_into();
    println!("the first step back from the end: {:.3} ms", ms(t));
    let place = w.now.clock;
    let mut dice = Dice(88172645463325252);
    let mut jumps: Vec<f64> = (0..20)
        .map(|_| {
            let c = dice.below(last);
            w.end_from_kept();
            let t = Instant::now();
            w.go(c);
            ms(t)
        })
        .collect();
    jumps.sort_by(|a, b| a.partial_cmp(b).unwrap());
    println!("a jump back to any place, 20 times: median {:.1} ms, worst {:.1} ms", jumps[10], jumps[19]);
    w.go(place);
    for (name, over) in [("back", true), ("back into", false)] {
        w.go(place);
        let mut times: Vec<f64> = Vec::new();
        for _ in 0..200 {
            let t = Instant::now();
            if !(if over { w.back() } else { w.back_into() }) {
                break;
            }
            times.push(ms(t));
        }
        times.sort_by(|a, b| a.partial_cmp(b).unwrap());
        if !times.is_empty() {
            println!("{name}, {} times: median {:.3} ms, worst {:.3} ms", times.len(), times[times.len() / 2], times[times.len() - 1]);
        }
    }
    w.go(place);
    w.forget();
    w.gap = 1 << 60;
    let t = Instant::now();
    w.back_into();
    println!("back with no kept state: {:.1} ms", ms(t));
    let t = Instant::now();
    let line = w.save();
    println!("save: {:.1} ms, {} characters", ms(t), line.len());
    let t = Instant::now();
    let p = Walk::paste(&line);
    println!("paste: {:.1} ms, {}", ms(t), if p.is_ok() { "the same moment" } else { "refused" });
    0
}
