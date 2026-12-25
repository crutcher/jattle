# Log of `yardstick`

The question: how many programs that nobody of us chose does the definition of Julia (`../definition`) get right?

## Forecast (written before any count; unchanged since)

Of the programs that ended or stopped: `tests/conformance/run` 75% as rc1; the examples of `Base`'s documentation 50%, since most show an array or a
type, and printing a type stops; all together **55% as rc1, 43% stop, 2% differ**. Without the stop at printing types: 75% as rc1. A tenth can't be wrapped.
Reached: 230 of the 310 written primitives, 85% of the step's cases.
