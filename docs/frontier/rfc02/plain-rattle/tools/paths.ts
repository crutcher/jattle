// The checker now sees the same top-level theorem as every other caller.
// No parsing of proof terms, test counts or dead slots is needed here.
import type { Plain } from "./plain";

export const call = (p: Plain) => `(F.launched ${p.args.join(" ")})`;
export const plain = (p: Plain) => `(λ k. F.plain k ${p.args.join(" ")})`;

export function paths(p: Plain, ghost: boolean): string {
    return `from Prim.Native.Nat use ℕ
${ghost ? "from std.List use []\n" : ""}from std.Logic use ◌↔◌
from julia.State use ${ghost ? "Val, " : ""}returned
from unknown.Common use Ends, i
from Rattle.plain_rattle.specs.Fuel use ${ghost ? "By, " : ""}Output
from Rattle.plain_rattle.specs.Return use Matches, iff, matches
use unknown.${p.module} as F
pub from unknown.${p.module} use tracks
`;
}
