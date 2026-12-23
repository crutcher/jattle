"""Writes crates/verne/lexer/src/names.rt (each token kind's name in Verne and in Julia) and src/names.rt
(each tree head's name in Julia), as `match`es over `Kind` and `Head`.

  python3 crates/verne/syntax/matchers/names.py

Run it when `Kind` (crates/verne/lexer/src/token.rt) or `Head` (crates/verne/syntax/src/tree.rt) changes. The
`match`es are exhaustive, so a kind or head that is added or renamed fails the build until this runs
again. Julia's names come from tests/conformance/lexer/julia_names.py and tools/python/spec_parse.py
(`HEAD_NAMES`), as the conformance tests and the spec checks read them.
"""
import pathlib
import re
import sys

# The repository's root, wherever its group puts this crate (#778): the directory with MODULE.bazel.
root = next(d for d in pathlib.Path(__file__).resolve().parents if (d / "MODULE.bazel").exists())
sys.path.insert(0, str(root / "tests/conformance/lexer"))
sys.path.insert(0, str(root / "tools" / "python"))
from julia_names import julia_name, julia_precedence  # noqa: E402
from spec_parse import HEAD_NAMES  # noqa: E402

body = re.search(r"pub enum Kind \{(.*?)^\}", (root / "crates/verne/lexer/src/token.rt").read_text(), re.S | re.M).group(1)
kinds = re.findall(r"^\s*(\w+)(\(\w+\))?,", body, re.M)


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


arms = []
prec_arms = []
for name, payload in kinds:
    if payload:
        continue
    arms.append(f"        Kind::{name} => ({quoted(name)}, {quoted(julia_name(name))}),")
    prec_arms.append(f"        Kind::{name} => {quoted(julia_precedence(name))},")

heads_body = re.search(r"pub enum Head \{(.*?)^\}", (root / "crates/verne/syntax/src/tree.rt").read_text(), re.S | re.M).group(1)
heads = re.findall(r"^\s*(\w+)(\(\w+\))?,", heads_body, re.M)
head_arms = []
for name, payload in heads:
    if payload:
        continue
    head_arms.append(f"        Head::{name} => {quoted(HEAD_NAMES.get(name, name.lower()))},")

kinds_out = f"""//! Each token kind's name, in Verne (its variant) and in Julia (as JuliaSyntax prints it, and as
//! the conformance corpus writes it). Written by crates/verne/syntax/matchers/names.py from token.rt; don't
//! edit it by hand. The `match` is exhaustive, so a kind that is added or renamed fails the build
//! until names.py runs again.

use crate::token::Kind;

/// The names of `kind` in Verne and in Julia, or `None` for an operator outside ASCII, which
/// Julia names by its character.
pub fn names(kind: Kind) -> Option<(&'static str, &'static str)> {{
    Some(match kind {{
{chr(10).join(arms)}
        Kind::UnicodeOperator(_) => return None,
    }})
}}

/// The precedence that Julia 1.14's token of `kind` carries (`PREC_PLUS`, ...), or `""` for none, or
/// `None` for an operator outside ASCII, whose precedence is its character's. A suffixed operator
/// carries its base kind's (#366).
pub fn precedence(kind: Kind) -> Option<&'static str> {{
    Some(match kind {{
{chr(10).join(prec_arms)}
        Kind::UnicodeOperator(_) => return None,
    }})
}}
"""
heads_out = f"""//! Each tree head's name in Julia, and (from crates/verne/lexer) each token kind's. Written by names.py
//! from crates/verne/syntax/src/tree.rt; don't edit it by hand. The `match` is exhaustive, so a head that
//! is added or renamed fails the build until names.py runs again.

pub use lexer::names::{{names, precedence}};
use syntax::tree::Head;

/// Julia's name of a head that isn't a token's kind, as JuliaSyntax prints it in a green tree, or
/// `None` for `Head::Token`, which is named by its kind.
pub fn head_name(head: Head) -> Option<&'static str> {{
    Some(match head {{
{chr(10).join(head_arms)}
        Head::Token(_) => return None,
    }})
}}
"""
(root / "crates/verne/lexer/src/names.rt").write_text(kinds_out)
(pathlib.Path(__file__).parent / "src/names.rt").write_text(heads_out)
print(f"wrote {len(arms)} kinds and {len(head_arms)} heads")
