// Optional refresh after the definition adds fields or constructors.
// EVAL_WORK here is the fresh folder printed by check.ts, containing
// its standalone print called roots. Review the diff in Support.antt.
import {support} from "./support"
import {writeFileSync} from "node:fs"
writeFileSync("src/Support.antt",support())
