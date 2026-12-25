//! `verne walk FILE` (RFC 02): steps through a run of the real machine, forwards and backwards. See README.md.

mod laws;
mod lines;
mod look;
mod pack;
mod page;
mod run;
mod session;
mod text;

use std::io::{BufRead, IsTerminal, Write};

use run::{Program, Walk};
use session::Session;

const USAGE: &str = "\
usage: walk FILE                 walk through a run of FILE
       walk --paste LINE         go on from a saved run (`-` reads the line from the input)
       walk --page OUT FILE [INTRO]  write the whole walk as a web page
       walk --run FILE           run FILE by the walker, with no questions
       walk --fuel N ...         give each top-level statement N moves
       walk --laws SEED N FILE...  check the walker's laws at N random points a program
       walk --time FILE          how long going back takes";

fn base_name(path: &str) -> Vec<u8> {
    path.rsplit('/').next().unwrap_or(path).as_bytes().to_vec()
}

pub fn open(path: &str, fuel: u64) -> Result<Walk, String> {
    match std::fs::read(path) {
        Ok(src) => Ok(Walk::new(Program::new(src, base_name(path), base_name(path), fuel))),
        Err(e) => Err(format!("can't read {path}: {e}")),
    }
}

fn put(s: &str) {
    let mut out = std::io::stdout();
    let _ = out.write_all(s.as_bytes());
    let _ = out.flush();
}

fn talk(walk: Walk, name: &str) -> u8 {
    let terminal = std::io::stdin().is_terminal();
    let mut s = Session::new(walk, std::io::stdout().is_terminal());
    if s.walk.now.seen == run::Seen::Quiet {
        s.walk.enter();
    }
    let n = s.walk.program.lines();
    put(&format!("{name}, {n} lines. `help` lists the commands.\n{}", s.show()));
    loop {
        put("(walk) ");
        let mut bytes = Vec::new();
        let read = std::io::stdin().lock().read_until(b'\n', &mut bytes);
        let line = String::from_utf8_lossy(&bytes).into_owned();
        match read {
            Ok(0) => {
                put("\n");
                return 0;
            }
            Ok(_) => {}
            Err(_) => return 1,
        }
        if !terminal {
            // So that a transcript reads as a session does.
            put(&format!("{}\n", line.trim()));
        }
        let told = s.answer(&line);
        put(&told);
        if let Some((file, page)) = s.to_write.take() {
            match std::fs::write(&file, page) {
                Ok(()) => put(&format!("Wrote {file}.\n")),
                Err(e) => put(&format!("can't write {file}: {e}\n")),
            }
        }
        if s.done {
            return 0;
        }
    }
}

fn pasted(w: Walk) -> u8 {
    let name = format!("{} (a saved run)", String::from_utf8_lossy(&w.program.shown));
    talk(w, &name)
}

fn run_file(mut w: Walk) -> u8 {
    w.end();
    for (f, b) in &w.log {
        if *f == 1 {
            let _ = std::io::stdout().write_all(b);
        } else {
            let _ = std::io::stdout().flush();
            let _ = std::io::stderr().write_all(b);
        }
    }
    let _ = std::io::stdout().flush();
    let (err, code) = w.report();
    let _ = std::io::stderr().write_all(&err);
    code
}

fn drive(args: Vec<String>) -> u8 {
    let mut args = args;
    let mut fuel = limits::cli().fuel;
    if args.len() > 2 && args[0] == "--fuel" {
        match args[1].parse::<u64>() {
            Ok(n) if n <= limits::cli().fuel => fuel = n,
            _ => {
                eprintln!("--fuel takes a number of moves, at most {}", limits::cli().fuel);
                return 2;
            }
        }
        args.drain(..2);
    }
    let words: Vec<&str> = args.iter().map(|a| a.as_str()).collect();
    let done = match words[..] {
        ["--paste", "-"] => {
            let mut line = String::new();
            let _ = std::io::stdin().read_line(&mut line);
            Walk::paste(&line).map(pasted)
        }
        ["--paste", line] => Walk::paste(line).map(pasted),
        ["--run", f] => open(f, fuel).map(run_file),
        ["--page", out, f] | ["--page", out, f, _] => open(f, fuel).and_then(|mut w| {
            // It opens at the last line, since one walks back from the end.
            w.end();
            w.back_into();
            page::page(&mut Session::new(w, false), words.get(3).unwrap_or(&""))
        }).and_then(|p| match std::fs::write(out, p) {
            Ok(()) => Ok(0),
            Err(e) => Err(format!("can't write {out}: {e}")),
        }),
        ["--time", f] => open(f, fuel).map(laws::time),
        ["--laws", seed, points, ref files @ ..] if !files.is_empty() => Ok(laws::laws(seed.parse().unwrap_or(1), points.parse().unwrap_or(6), files, fuel)),
        // For `lines_against_julia.jl`: each file's lines that have a mark with a statement of its own, by statement.
        ["--lines", ref files @ ..] => {
            for f in files {
                let Ok(mut w) = open(f, fuel) else { continue };
                w.end();
                for (i, l) in w.lowered.iter().enumerate() {
                    let last = w.lowered.get(i + 1).map_or(w.tables.len(), |n| n.before);
                    let mut lines: Vec<usize> = Vec::new();
                    for t in std::iter::once(&l.table).chain(w.tables[l.before..last].iter()) {
                        for k in t.starts.iter().filter(|k| **k > 0) {
                            lines.push(t.marks[*k as usize - 1].line);
                        }
                    }
                    lines.sort();
                    lines.dedup();
                    let lines: Vec<String> = lines.iter().map(|n| n.to_string()).collect();
                    println!("{f}\t{}\t{}", i + 1, lines.join(","));
                }
            }
            Ok(0)
        }
        [f] if !f.starts_with("--") => open(f, fuel).map(|w| talk(w, f)),
        _ => Err(USAGE.to_string()),
    };
    match done {
        Ok(code) => code,
        Err(e) => {
            eprintln!("{e}");
            2
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    // The evaluator's helpers recurse along a program's nesting, as `verne`'s do, so the same 1 GiB of stack.
    let (code, _) = std::thread::join_with_stack(1 << 30, move || drive(args), || ());
    std::process::exit(code as i32);
}
