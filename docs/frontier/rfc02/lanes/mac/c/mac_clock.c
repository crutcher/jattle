// The Mac's clock for Julia and the engine alike: this thread's own cycle counters, split by kind of core (thread_selfcounts,
// flavour THSC_CPI_PER_PERF_LEVEL; level 0 is Performance, level 1 Efficiency). Checked with 45,000 dependent multiplications, which
// have to take 135,000 cycles and gave 135,820, and with `taskpolicy -b`, whose cycles all land in level 1.
// `sample_ns` gives the cycles since `sample_start` as nanoseconds at 3.5 GHz, or -1 if over 0.1% of them were on an efficiency core.
#include <stdint.h>
#include <sys/syscall.h>
#include <unistd.h>
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
struct cpi { uint64_t instructions, cycles; };
static __thread struct cpi from[2];
void sample_start(void) { syscall(186, 2, from, sizeof from); }
double sample_ns(void) {
    struct cpi to[2]; if (syscall(186, 2, to, sizeof to)) return -1;
    double p = to[0].cycles - from[0].cycles, e = to[1].cycles - from[1].cycles;
    return e > 0.001 * p ? -1 : p / 3.5;
}
double clock_if_whole(void) { return 1; }
