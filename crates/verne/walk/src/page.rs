//! A walk as one web page: every stop of the run, with its calls, names, objects and output, and a slider. The page
//! needs no server and nothing from the network. It only replays what the machine's states were.

use std::collections::HashMap;

use base::values::Value;

use crate::look::{object, show, text};
use crate::run::{Seen, NEVER};
use crate::session::Session;

const PAGE: &str = include_str!("page.html");

/// The most stops a page has, the most for which each has its own line to paste, and the most calls it shows at one.
const MOST: u64 = 4000;
const LINES: u64 = 400;
const CALLS: usize = 40;
/// About the most bytes a page takes.
const ROOM: usize = 24_000_000;

fn quoted(s: &str) -> String {
    let mut out = String::from("\"");
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            // So that no text can close the page's script.
            '<' => out.push_str("\\u003c"),
            c if (c as u32) < 32 || c as u32 == 0x2028 || c as u32 == 0x2029 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn listed(xs: &[String]) -> String {
    format!("[{}]", xs.join(","))
}

/// Texts that come back often, each written once.
struct Table {
    all: Vec<String>,
    index: HashMap<String, usize>,
    bytes: usize,
}

impl Table {
    fn new() -> Table {
        Table { all: Vec::new(), index: HashMap::new(), bytes: 0 }
    }
    fn put(&mut self, s: String) -> usize {
        if let Some(i) = self.index.get(&s) {
            return *i;
        }
        let i = self.all.len();
        self.bytes += s.len();
        self.all.push(s.clone());
        self.index.insert(s, i);
        i
    }
}

fn value(s: &Session, v: &Value) -> String {
    match v {
        Value::Ref(_, c, n) => format!("[{},{}]", object(*c), quoted(&text(n))),
        _ => quoted(&show(v, s.walk.heap())),
    }
}

/// The objects a value leads to.
fn reach(s: &Session, v: &Value, found: &mut Vec<usize>) {
    match v {
        Value::Ref(_, c, _) => {
            let c = *c as usize;
            if !found.contains(&c) && found.len() < 61 {
                found.push(c);
                for f in &s.walk.heap()[c].fields {
                    reach(s, f, found);
                }
            }
        }
        Value::Tuple(xs) => xs.iter().for_each(|x| reach(s, x, found)),
        Value::Instance(_, _, t) => reach(s, t, found),
        _ => {}
    }
}

/// The page, with `intro` above it, one paragraph a line. It has a step for each stop, and one more wherever the run
/// comes back to a line around the one it was on, so that what changes between two steps is the first one's doing.
pub fn page(s: &mut Session, intro: &str) -> Result<String, String> {
    let here = s.walk.now.clock;
    s.walk.end();
    let total = s.walk.now.stops;
    let ending = match &s.walk.now.ended {
        Some(cli::Ending::Ran(base::values::Outcome::Ok(_))) => "The run ended.",
        Some(cli::Ending::RanOut) => "The run used up its moves.",
        _ => "The run ended with an error.",
    };
    let (report, _) = s.walk.report();
    let output = s.walk.log.clone();
    let first = if total > MOST { total - MOST + 1 } else { 1 };
    s.walk.go_to_stop(first);
    let (mut calls, mut objs, mut steps, mut lines) = (Table::new(), Table::new(), Vec::new(), Vec::new());
    let mut open = 0;
    let mut told = Ok(());
    loop {
        if s.walk.now.clock <= here {
            open = steps.len();
        }
        let over = s.walk.now.ended.is_some();
        let mut seen = Vec::new();
        let mut chain = Vec::new();
        let mut line = 0;
        let lined: Vec<usize> = (0..s.walk.now.acts.len()).filter(|i| s.walk.line(*i).is_some()).collect();
        let left_out = lined.len().saturating_sub(CALLS);
        for i in lined.into_iter().skip(left_out) {
            let l = s.walk.line(i).unwrap();
            line = l;
            let act = s.walk.now.acts[i].born;
            let mut names = Vec::new();
            let locals = s.walk.locals(i);
            if i == 0 {
                for (k, g) in s.walk.globals().iter().enumerate() {
                    let Some((n, v)) = s.walk.data().into_iter().find(|(n, _)| *n == g.name).map(|(n, v)| (n.to_vec(), v.clone())) else { continue };
                    let hidden = locals.iter().any(|l| l.name == n);
                    reach(s, &v, &mut seen);
                    let shown = if hidden { format!("{} (the global)", text(&n)) } else { text(&n) };
                    names.push(format!("[{},{},\"g{k}\"]", quoted(&shown), value(s, &v)));
                }
            }
            for l in locals {
                if let Some(v) = l.value {
                    reach(s, &v, &mut seen);
                    names.push(format!("[{},{},\"v{act}.{}\"]", quoted(&text(&l.name)), value(s, &v), l.slot));
                }
            }
            let f = match s.walk.function(i) {
                Some(f) => text(&f),
                None => "the top".to_string(),
            };
            chain.push(format!("{{\"id\":{act},\"f\":{},\"line\":{l},\"names\":{}}}", quoted(&f), listed(&names)));
        }
        let more = seen.len() > 60;
        seen.truncate(60);
        seen.sort();
        let mut cards = Vec::new();
        for c in seen {
            let cell = &s.walk.heap()[c];
            let decl = &s.walk.now.state.m.process.defs.decls[cell.decl as usize];
            let fields: Vec<String> =
                decl.fields.iter().zip(cell.fields.iter()).enumerate().map(|(k, (n, v))| format!("[{},{},\"f{}.{k}\"]", quoted(&text(n)), value(s, v), c + 1)).collect();
            cards.push(format!("{{\"id\":{},\"t\":{},\"fields\":{}}}", c + 1, quoted(&text(&cell.name)), listed(&fields)));
        }
        let mut step = format!("{{\"n\":{},\"l\":{line},\"c\":{},\"o\":{},\"p\":{}", s.walk.now.stops, calls.put(listed(&chain)), objs.put(listed(&cards)), s.walk.now.out_len);
        if left_out > 0 {
            step.push_str(&format!(",\"out\":{left_out}"));
        }
        if more {
            step.push_str(",\"more\":1");
        }
        if over {
            step.push_str(",\"end\":1");
        }
        if s.walk.now.seen == Seen::Quiet {
            step.push_str(",\"mid\":1");
        }
        if s.walk.now.seen == Seen::Back {
            step.push_str(",\"back\":1");
            if let Some(g) = s.returned() {
                step.push_str(&format!(",\"gave\":{}", quoted(&g)));
            }
        }
        step.push('}');
        steps.push(step);
        if total <= LINES {
            lines.push(quoted(&s.walk.save_short()));
        }
        if calls.bytes + objs.bytes > ROOM {
            told = Err("this walk is too big for a page: its calls or its objects are too many".to_string());
            break;
        }
        if over {
            break;
        }
        // On to the next stop, or to where the line around goes on.
        loop {
            let was = s.walk.now.act().since;
            let seen = s.walk.step();
            let a = *s.walk.now.act();
            let defines = s.walk.now.depth() == 0 && s.walk.now.ended.is_none() && s.walk.lowered[s.walk.now.begun - 1].defines;
            if seen != Seen::Quiet || (a.since != was && a.since == s.walk.now.clock && a.last != NEVER && a.mark != 0 && !defines) {
                break;
            }
        }
    }
    s.walk.go(here);
    told?;
    let src: Vec<String> = text(&s.walk.program.src).trim_end().split('\n').map(quoted).collect();
    let out: Vec<String> = output.iter().map(|(f, b)| format!("[{f},{}]", quoted(&text(b)))).collect();
    let data = format!(
        "{{\"src\":{},\"calls\":{},\"objs\":{},\"steps\":{},\"lines\":{},\"out\":{},\"report\":{},\"ending\":{},\"total\":{total},\"open\":{open}}}",
        listed(&src),
        listed(&calls.all),
        listed(&objs.all),
        listed(&steps),
        listed(&lines),
        listed(&out),
        quoted(&text(&report)),
        quoted(ending),
    );
    let plain = |t: &str| t.replace('&', "&amp;").replace('<', "&lt;");
    let name = plain(&text(&s.walk.program.shown));
    let intro: String = intro.lines().map(|l| format!("<p>{}</p>\n  ", plain(l))).collect();
    // One pass, so that nothing put in is taken for a place to fill.
    let mut page = String::new();
    let mut rest = PAGE;
    while let Some((i, (word, new))) = [("@TITLE@", &name), ("@INTRO@", &intro), ("@DATA@", &data)].into_iter().filter_map(|t| rest.find(t.0).map(|i| (i, t))).min_by_key(|f| f.0) {
        page.push_str(&rest[..i]);
        page.push_str(new);
        rest = &rest[i + word.len()..];
    }
    page.push_str(rest);
    Ok(page)
}
