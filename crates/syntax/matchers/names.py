"""Writes src/names.rt: each token kind's name in Jattle and in Julia, as a `match` over `Kind`.

  python3 crates/syntax/matchers/names.py

Run it when `Kind` (crates/syntax/src/token.rt) changes. The `match` is exhaustive, so a kind that
is added or renamed fails the build until this runs again. Julia's names come from
tests/conformance/lexer/julia_names.py, as the conformance tests read them.
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "tests/conformance/lexer"))
from julia_names import julia_name  # noqa: E402

body = re.search(r"pub enum Kind \{(.*?)^\}", (root / "crates/syntax/src/token.rt").read_text(), re.S | re.M).group(1)
kinds = re.findall(r"^\s*(\w+)(\(\w+\))?,", body, re.M)


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


arms = []
for name, payload in kinds:
    if payload:
        continue
    arms.append(f"        Kind::{name} => ({quoted(name)}, {quoted(julia_name(name))}),")

out = f"""//! Each token kind's name, in Jattle (its variant) and in Julia (as JuliaSyntax prints it, and as
//! the conformance corpus writes it). Written by names.py from crates/syntax/src/token.rt; don't
//! edit it by hand. The `match` is exhaustive, so a kind that is added or renamed fails the build
//! until names.py runs again.

use syntax::token::Kind;

/// The names of `kind` in Jattle and in Julia, or `None` for an operator outside ASCII, which
/// Julia names by its character.
pub fn names(kind: Kind) -> Option<(&'static str, &'static str)> {{
    Some(match kind {{
{chr(10).join(arms)}
        Kind::UnicodeOperator(_) => return None,
    }})
}}
"""
(pathlib.Path(__file__).parent / "src/names.rt").write_text(out)
print(f"wrote {len(arms)} kinds")
