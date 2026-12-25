//! A walk as one web page: every stop of the run, with its calls, names, objects and output, and a slider. The page
//! needs no server and nothing from the network. It only replays what the machine's states were.

use base::values::Value;

use crate::look::{object, show, text};
use crate::run::Seen;
use crate::session::Session;

const PAGE: &str = include_str!("page.html");

/// The most steps a page has, and the most for which each has its own line to paste.
const MOST: u64 = 5000;
const LINES: u64 = 400;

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

/// An index of a text in a table, which gets it if it is new.
fn index(table: &mut Vec<String>, s: String) -> usize {
    // What was there last is most often there again.
    match table.iter().rposition(|t| *t == s) {
        Some(i) => i,
        None => {
            table.push(s);
            table.len() - 1
        }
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
            if !found.contains(&c) && found.len() < 60 {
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

/// The page, with `intro` above it, one paragraph a line.
pub fn page(s: &mut Session, intro: &str) -> Result<String, String> {
    let here = s.walk.now.clock;
    let stop_here = s.walk.now.stops;
    s.walk.end();
    let total = s.walk.now.stops;
    let ending = match &s.walk.now.ended {
        Some(cli::Ending::Ran(base::values::Outcome::Ok(_))) => "The run ended.",
        Some(cli::Ending::RanOut) => "The run used up its steps.",
        _ => "The run ended with an error.",
    };
    let (report, _) = s.walk.report();
    let output = s.walk.log.clone();
    let first = if total > MOST { total - MOST + 1 } else { 1 };
    s.walk.go_to_stop(first);
    let (mut calls, mut objs, mut steps, mut lines) = (Vec::new(), Vec::new(), Vec::new(), Vec::new());
    let mut open = 0;
    loop {
        if s.walk.now.stops == stop_here {
            open = steps.len();
        }
        let over = s.walk.now.ended.is_some();
        let mut seen = Vec::new();
        let mut chain = Vec::new();
        let mut line = 0;
        for i in 0..s.walk.now.acts.len() {
            let Some(l) = s.walk.line(i) else { continue };
            line = l;
            let mut names = Vec::new();
            let locals = s.walk.locals(i).into_iter().filter_map(|l| l.value.map(|v| (text(&l.name), v)));
            let globals: Vec<(String, Value)> = if i == 0 { s.walk.data().into_iter().map(|(n, v)| (text(n), v.clone())).collect() } else { Vec::new() };
            for (n, v) in locals.chain(globals) {
                reach(s, &v, &mut seen);
                names.push(format!("[{},{}]", quoted(&n), value(s, &v)));
            }
            let f = match s.walk.function(i) {
                Some(f) => text(&f),
                None => "the top".to_string(),
            };
            chain.push(format!("{{\"id\":{},\"f\":{},\"line\":{l},\"names\":{}}}", s.walk.now.acts[i].born, quoted(&f), listed(&names)));
        }
        seen.sort();
        let mut cards = Vec::new();
        for c in seen {
            let cell = &s.walk.heap()[c];
            let decl = &s.walk.now.state.m.process.defs.decls[cell.decl as usize];
            let fields: Vec<String> = decl.fields.iter().zip(cell.fields.iter()).map(|(n, v)| format!("[{},{}]", quoted(&text(n)), value(s, v))).collect();
            cards.push(format!("{{\"id\":{},\"t\":{},\"fields\":{}}}", c + 1, quoted(&text(&cell.name)), listed(&fields)));
        }
        let mut step = format!("{{\"n\":{},\"l\":{line},\"c\":{},\"o\":{},\"p\":{}", s.walk.now.stops, index(&mut calls, listed(&chain)), index(&mut objs, listed(&cards)), s.walk.now.out_len);
        if over {
            step.push_str(",\"end\":1");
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
        if over {
            break;
        }
        s.walk.enter();
    }
    s.walk.go(here);
    let src: Vec<String> = text(&s.walk.program.src).trim_end().split('\n').map(quoted).collect();
    let out: Vec<String> = output.iter().map(|(f, b)| format!("[{f},{}]", quoted(&text(b)))).collect();
    let data = format!(
        "{{\"src\":{},\"calls\":{},\"objs\":{},\"steps\":{},\"lines\":{},\"out\":{},\"report\":{},\"ending\":{},\"total\":{total},\"open\":{open}}}",
        listed(&src),
        listed(&calls),
        listed(&objs),
        listed(&steps),
        listed(&lines),
        listed(&out),
        quoted(&text(&report)),
        quoted(ending),
    );
    let plain = |t: &str| t.replace('&', "&amp;").replace('<', "&lt;");
    let name = plain(&text(&s.walk.program.shown));
    let intro: String = intro.lines().map(|l| format!("<p>{}</p>\n  ", plain(l))).collect();
    Ok(PAGE.replace("@TITLE@", &name).replace("@INTRO@", &intro).replace("@DATA@", &data))
}
