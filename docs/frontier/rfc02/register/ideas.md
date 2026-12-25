# Ideas that we have considered

Every idea that we found in the RFC 02 study and the research notes made outside our sessions, in our own design dossiers, surveys, red teams and side projects, and what became of it. **It's here so that nobody has to wonder whether something was looked at.** Those outside sources weren't fully reviewed, so an idea from them is a lead; where its claim was checked, the row says so. Made on 2026-12-25 by five readers, with corrections by two of them; the judgement *taken* or *parked* follows the plan of that day.

| Status | Ideas |
|---|---|
| New: in no plan of ours when it was found | 36 |
| Parked: good, and waits for something | 96 |
| Taken: in the plan, built, or on `main` | 87 |
| Tried, with a result | 33 |
| Refused, with the reason | 15 |
| Overtaken by today's code | 7 |
| Real, but another RFC's or `main`'s work | 37 |

*Study* is the RFC 02 foundations study (E1 to E10 are its experiments), *notes* the research notes (`VRN-…`, `WU-…`, `DEC-…`), P1 to P7, X and S1 to S10 our dossiers and surveys.

## New: in no plan of ours when it was found

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Canary programs that fire when a Julia or Rattle quirk we copy or work around changes. | bump compares lowered code only; nothing watches quirks or prover workarounds. | VRN-TCB-05; WU-018; bunsen |
| base | Count how often Base programs really need a type inference answer, and refuse the others, before carrying recorded answers. | It reports few array tests and no manual doctests reaching the empty-collection query; bears on the image's 78,153 answers. | RFC 06 page stage 0 |
| control | A foreign callback must not get a fresh allowance or drop the caller's stack; refuse until designed. | No rule for callbacks from C; needed before any ccall that calls back. | study E7; papers coroutines; S5 |
| control | A reply is used once; resuming a request twice is refused. | Matters once hosts hold paused runs; no plan item states it. | study E7, M23 |
| control | Build error reports after the run, as more program: Julia computes "closest methods" and showerror when printing. | Computing them at the throw gives wrong text once try exists. Handlers are about to land. | X5 |
| dispatch | State method choice as strict subtyping, and list only the cases that need Julia's specificity rules. | Concrete input for replacing rc1's 1,390 unexplained lines with a rule one can say. | bold.md: 98% of 104,412 choices; 133 cases need the rules |
| endings | Fix an error's payload as bytes when it is emitted, so a later mutation cannot change what was reported. | Matters once a handler or a REPL runs after an error whose value is mutable. | RFC 01 page; master plan |
| engines | A compiled loop that gives up midway must not leave arrays changed: check beforehand or keep a copy. | A warning with no home in draft 4. | night lanes report |
| engines | Answer "is this a primitive type" from a flag on the type: that chain alone is about 12% of all steps. | A small lemma about types, no method proof needed. | kernel HOTTEST.md |
| engines | Make unaligned wide loads from string bytes and type-layout reads cheap early: every program needs them. | Every string hash and about 1,500 layout reads a program. | SHAPES-IN-PRACTICE.md |
| limits | Prove physical fit with a cost model of frames, roots and allocation, as CakeML does. | Nothing in the plan bounds memory physically; P3 says only test it. | study design/02; S8; S5; papers cakeml20 |
| meaning | Check a small structural summary of lowered code against the scope tree on random programs, without Julia. | Handlers balance, slot and arity counts; cheap check where the theorem doesn't reach. | notes VRN-RFC04-05; bunsen review |
| meaning | Report in CI what share of conformance statements the lowering theorem actually covers. | Cheap metric; pass rates hide unproved paths. No issue or plan item found. | notes VRN-RFC04-03 |
| memory | Keep in a waiting call only the slots it will still read, using live-slot maps per call site. | Waiting frames with many locals cost gigabytes; also gives a collector fewer roots. | comparative matrix (CakeML); stackless analysis |
| memory | Specify identity by ===, and don't promise that objectid values are never reused after an object dies. | It reports Julia reusing them; a spec claiming unique ids would differ from Julia. | RFC 03 page |
| primitives | Decide what runs eval at run time: the new definition needs Julia's own lowerer in its image, against the decision. | Refused as meaning, yet both night implementations run them as data. | night report on the definition; decision D1 |
| primitives | Loading Base from files must also rebuild method tables, type objects and the tables now copied from rc1. | Draft 4's loading question speaks only of lowering; 2.3 million objects and the method tree come from the image. | kernel LEDGER.md |
| primitives | Run Base with Verne's own parser and lowerer: the 204 passes used Julia's, and rc1's inference answers. | "Nothing borrowed at run time" means no running Julia; the image holds 78,153 inference answers. | night kernel report; LEDGER.md |
| process | Put the night's open decisions (muladd, NaN, bounds, method rule, values) in the register; it holds two. | Draft 4 says decisions are there. Definition and kernel disagree on muladd (always fused, or as rc1). | register decisions.md; night reports |
| proofs | Build shared float rounding lemmas before proving floating functions; rounding alone took 436 lines in isqrt. | Stated as the open cost of floating point. | night prove-base report |
| proofs | Check that the proved functions' code is the same when Verne lowers Base; only 34% of statements match rc1's. | The 22 proofs are about rc1's lowered code. The update-cost script compares rc1 with a nightly, not with our lowerer. | METAPLAN draft 4 wave 2; register C5 |
| proofs | Lint specs for capitalised pattern names that silently capture, and for extra axioms or marks. | A silent wrong spec; no plan item or issue found. | VRN-TCB-02; WU-005 |
| proofs | Prove once that a closed block of statements writing fresh slots can be reasoned about apart from the code around it. | Would let proofs of Base functions reuse loop and block lemmas rather than list every path. | formal verification page s6 |
| proofs | Replay all proofs through the slow verified kernel from a cold cache, at releases. | Nothing in CI or plan does it; found no script on main. | VRN-TCB-01; rattle TCB review |
| proofs | Say in the binary's promise that native stack size and failed allocation lie outside what Rattle's model proves. | A for-ever contract on written bytes would otherwise read as also promising no crash. | TCB review, wall 4 |
| proofs | Use main's proved loop lemmas and state triples for the interpreter's Rattle loops instead of writing new ones. | Total, escape and partial triples and a standard loop-tail lemma are reported merged. | deep review; TCB review; RFC 03 page |
| proofs | When choosing a representation, count the proof lines edited by each later addition: end of input, a handler, a frame array. | The first machine's size hides the main cost, which is what each new state field or constructor breaks. | study research/precedents |
| speed | Native code for twenty hot methods gains at most 1.8 times; put small bodies at the call site instead. | Overturns "80 methods take 73% of steps" (bold.md) and the toy's 80 methods giving 9 times; nobody says so. | kernel HOTTEST.md |
| speed | Set the interpreter's stop rule against the speed table: 100 times slower than the kernel means seconds per small program. | A median program takes 8 million kernel steps at 17-45 ns; times 100 is 14-36 s, so start-up goals fail silently. | draft 4 B4 and wave 1; night kernel report |
| testing | Check that a program printing forever keeps flat memory and that its prompt appears before it reads. | A proved prefix law says nothing about growth or delivery; applies to the interpreter and the binary. | study plan/adoption gates G7 |
| testing | Every compiled loop must be tested on changed inputs and random loops from the first day. | Fixed inputs hid 25 wrong loops; draft 4's print trial has only a speed bar. | night lanes report |
| testing | One acceptance program for every engine: print, mutate, read a Boolean, return into a refused assignment, pause after every move. | Crosses output, heap, input, a failing store after return and resumption in one small test. | study README, first coding session |
| testing | Test every faked C answer against rc1; a written reason is not a check, and three stubs lied. | Matters when the interpreter marks rows unproved. | kernel LEDGER.md |
| tools | Use JuliaInterpreter.jl as a second reference when checking statement-by-statement stepping and source positions against rc1. | Line and scope errors were the walker's largest class; whether it runs on 1.14 is unchecked. | study precedents; comparative survey |
| types | Keep type inference outside the state as a request: run as ordinary code it writes caches the definition has no place for. | "Compute in the kernel" clashes with "a question writes nothing". | SHAPES-IN-PRACTICE.md |
| types | Publish the open-world subtype semantics and completeness as a short paper. | Cheap visibility; no plan item. Not checked for novelty. | notes VRN-RFC11-03 |

## Parked: good, and waits for something

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Allocate and never free is not enough: measure memory on long Base runs. | Nothing is ever freed in the night's kernel. | kernel report |
| base | Give a one-task current_task and locks, so Base's input and output code loads before there are real tasks. | A small stand-in separate from the tasks work; check first what the night kernel already does. | master plan; VRN-RFC02-19 |
| control | Before handlers reach main, move exceptions being handled and the scope to the task, and restore scope at leave. | Only the new definition has it; draft 4 ports the old handlers "alone", where they sit in Process. | P4 D2, D6, D7; draft 3 D5 |
| control | Keep an accurate table of statement positions beside lowered code, not inside statements. | Walk found lines and scopes caused most errors; waits for lowering to return them. | VRN-RFC02-17; WU-015; walk decision 1 |
| control | Keep every exception raised inside catch or finally on one stack, so Julia's caused-by chain can be printed. | Handlers keep the stack; the report and finally in lowering were still open. | master plan 2.2 |
| control | Let a frame wait for one "run a thunk at top level", so include, eval and module bodies share it. | Loading Base from its files needs exactly this nesting. | X9 |
| control | Make a source position a source and an offset, with a list of sources in the process. | Errors from included files, such as Base's own, otherwise name the wrong file. | X8 |
| control | Make the code checker refuse a handler left twice; the proved handlers branch accepts it. | Known hole, one local check closes it; also that branch never built lowering and the CLI. | P4 D2; S4 2.4 |
| control | Model multi-language interop between Julia and Rattle or GPU kernels as a formal boundary (DimSum). | No consumer; waits for kernels calling across. | processed bunsen, itrees; S8 |
| control | Running a program that sandboxes untrusted agent code is a real daily need that limits and requests as data already serve. | P5 judged it "real and undervalued", not userless. | P5 idea table |
| control | Unwind one frame per move so a host can stop or collect during unwinding. | Only matters if a host must interrupt unwinding. | S2 X3; study E5; processed RFC02 |
| dispatch | Call sites and compiled code record the range of worlds in which they were checked. | Fast engine design. | P2 S6; study E6 |
| dispatch | Decide whether method choice copies Julia's history-dependent order after a redefinition, or depends only on the live methods. | Filed; Julia since 1.12 can call a call ambiguous because of an overwritten method. The one-sentence order must say which. | DEC-004; crutcher/verne#1174 |
| endings | A REPL goes on after an error or limit, clearing the old exception stack. | Waits for a REPL (M11); found entry never clears excs. | P4 D6 |
| endings | A deadlock ends the run and names who waits for what, unlike Julia which hangs. | Waits for tasks. | P4 D4 |
| endings | An effect may be answered with failure, so writes need acknowledgments, not blind traces. | Register M4: what a write is answered depends on all said before. | study design/04, D08; register M4; crutcher/verne#2191 |
| engines | A proved table-driven generator, one lemma a row, instead of a checker. | Waits for a GPU or code backend to prove. | P6 T3 |
| engines | Calculate the machine from the recursion by the continuation-passing recipe, so new frames are forced not guessed. | Method for designing finally and task frames; nobody tried it. | S8 #8; study precedents; papers ager03; S2 paper 10 |
| engines | Charge limits and poll only at calls and backward jumps. | Host's own unit per engine was decided; applies to the fast engine. | P2; P5; S5 #8 |
| engines | Compile K or graphs through Rattle's MIR semantics with one theorem. | Research only; extending exprc refused as too big. | P2 S3 option c; S6 |
| engines | Compiler stages of RFC 13 run on an engine, so the definition never learns their code. | Waits for main's compiler step 0. | register Q7; M2 |
| engines | Expose captured continuations or choice operators to Julia programs. | Changes the language; only as a named experiment. | side project 6; study level E; processed itrees; choices |
| engines | Fused register instructions chosen by a program from counted pairs, judged by the checker. | Toy gave 9 ns per fib call; waits for the fast engine. | side project 11; P2; blocks numbers |
| engines | Generate Rattle source with a contract and proof for each compiled function (verne build). | Waits for print trial and proof-writing scripts. | P2 S3; side project 10; bold |
| engines | Give a new engine to a fresh agent that sees only the definition and count what it had to ask. | Good test of the contract; waits for a proved engine. | side project 3; clean sheet 14; bold |
| engines | Keep a source position and the live slots recoverable at every safe point, for later compiled code and the collector. | Dear to add after the frame layout settles. | S5 lessons; CoreJIT, SafeJIT |
| engines | Position in a run is the reference's own count, given by other engines only at places they can map. | Open; matters for walking and moving runs between engines. | open Q7; P5; P1 |
| engines | Prove one unlike second engine early: own values, frames and heap, a struct statement, an escape, a mutable object. | Draft 4 builds an interpreter over the definition's own state: no new values, no decode cost, no escape. | P2 E2; red team 1-2; draft 3 Engine proof |
| engines | Resolved code with slots and ranges checked once, running unknown statements by the reference step. | Draft 4 has the definition interpreter first; speed lowered as target. | P2 S1-S4; D11 |
| engines | Specialise the step over one known method and prove the residual code once. | print session does the loop form; set a speed bar first. | S8 #7; P2 T4 |
| engines | Untrusted generator plus a small verified checker, in place of a proved optimiser. | Agreed rule; no checker written yet. | loosened L4; S5; S8 #4; P2 |
| gpu | Autobatch parallel reductions as any tree of tasks, matching Julia's sum tree. | Needs the sum-tree test. | blocks theory 5 |
| gpu | Before claiming CPU and GPU agree, test each PTX instruction on a grid of corner values against the model. | The ten-million-input hash tests two programs, not the instruction model. | P6 T2 |
| gpu | Exact Float64 in software over 32-bit integers to reach any browser's GPU. | Side project; speed unknown. | side project 5 |
| gpu | Keep a scheduled GPU step: prove a kernel call does what Julia does, or drop the CPU-and-GPU target. | Draft 4 keeps target B5 and has no GPU work in any wave. | P6 theorem 3; draft 3 Kernel call |
| gpu | Run Verne on ARM under an emulator, then natively via a port of the kernel. | C and rc1 hashes already match on ARM. | side project 16; A3; S7 |
| gpu | Stage kernels: scalars only, then arrays read by all and written at own index. | Waits for Kernel call proof. | P6 T6; S7 |
| gpu | Test another vendor's GPU on the instruction grid. | Deferred until a VM is set up. | lead 1 |
| limits | A finished run's moves and deepest stack give its exact sufficient limits, so verne can say what a program needed. | Not new: draft 4 lists it among laws kept from the study. Still unproved. | study design/03; METAPLAN 2b |
| limits | A long native operation gets an allowance and may give up leaving the state unchanged. | Proved prefix law survives; pure work in a row stays uncounted. | red team 5; D3a; P1 D6; P3 D6 |
| limits | Census registered packages for code that recovers from a stack overflow; over 2% outside tests reopens the decision. | A fixed kill test that never ran; only Julia's own repository was searched. | P1 M6; draft 3 |
| limits | Check that each host's profile really reaches both evaluators, with tiny unmistakable limits. | Filed (crutcher/verne#1727); study's injection test not built. | study E1; S2; register F22 |
| limits | Count fuel upward in the host's notes, not down inside the state, so more fuel is not another state. | 169 lines of lemmas exist only because of today's shape; a drafted comment for main was not recorded as posted. | meaning ARCHITECTURE.md; report to crutcher/verne#1688 |
| limits | No program of any nesting can crash the host stack: clone, drop, print and === use worklists. | Filed crutcher/verne#1728; chains of 10 million done on 256 KB stack; waits for new value form. | B3; X3; VRN-RFC02-08; WU-010; P3 F8 |
| limits | Out of memory must end with a message and the output so far, not a core dump. | Filed crutcher/verne#1737. | red team 5; register F24 |
| limits | Prove one program's memory stays bounded, such as a million-object loop with few live cells. | Waits for collector proofs. | side project 13 |
| limits | Report the least moves and depth a finished run needed, once the host counts them. | Draft 4 keeps it, with a warning: today fuel is returned to the caller and counts nothing. No work owns it. | draft 4 s2b, the study's law R |
| limits | Split the limits record into stack, budget and capability parts. | Tidiness only; wait for a second kind of engine budget. | VRN-RFC12-04; bunsen |
| meaning | A separate, named profile for faster numerics that may change floating-point answers, never implicit. | Waits for a kernel where the gain matters; exact reference profile first. | study choices; P6 T4 |
| meaning | Give a meaning to programs that never end and keep printing, not only to finished runs. | Finite looks cover output so far; waits for a theorem about one endless program and for lowering's side. | side project 1; P1; P7; S8 #1; S4 |
| meaning | Never verify inference; accept untrusted type hints and check them in one proved pass. | Waits for a fast engine that needs types; kill if under 9 of 10 slots confirmed. | clean sheet 3; bold |
| meaning | Put one user-facing sentence beside the theorem, with the count of programs agreeing with rc1, in every gate. | Draft 4 has no such sentence and Gate 1 names no count; a risk row keeps the count. | draft 3 s1, s5; red team |
| meaning | Run one step of the machine on types instead of values to get inference from the same semantics. | Proved on a toy; B8 dropped as a target; needs a question about inference. | side project 4; X11; P7 B8; DESIGN B8 |
| meaning | Run the step on symbols to get a prover's step for proofs about programs. | paths.py does a form of this by computing paths at variables. | DESIGN B8; P5; S5 |
| meaning | State the promise both ways: an engine must also finish whatever the definition finishes, given enough room. | Draft 4 s2 item 4 asks only that engine steps are moves; an engine that gives up passes. | draft 3 s1; red team; P1; S8 |
| meaning | State the throw case of lowering's simulation strongly enough that a catch block can read locals. | Gate for lowering try; waits for handlers on main. | P4; VRN-RFC02-12; S2 idea B; WU-013 |
| meaning | Test that no input enters unlogged (hash order, address, clock) by running twice and comparing states. | Open question; cheap test, not yet run. | register Q9; open O13; clean sheet |
| memory | A saved run carries its code by hash across versions. | Waits for a saved format that lasts. | P5; P3 T4; S4 |
| memory | A saved run is validated, or replayed, when it comes from a stranger. | A forged line can start an impossible state. | walk decision 3; P5 |
| memory | Allow memory presence to be checked at load and abort, before proving the collector keeps everything. | Picked as first step in P3. | P3 D3 abort first |
| memory | Decide finalizers, weak references and address observations before a collector's roots are fixed. | Order of finalizers is not promised; no design. | study E4; S5; L2; P4 |
| memory | Deep values are compared and dropped without using the host stack. | 10 million levels ran on a 256 KB stack; 36 s mostly lock cost. | P3 F8; crutcher/verne#1645 |
| memory | Frames live end to end in two arrays a task, no allocation per call. | Time it first; drop if allocation is under 15% of fib. | VRN-RFC02-05; P3 D5; study E9 |
| memory | Heap versions share parts, so snapshots and backward steps are cheap. | Only if replay is too slow; back now takes 0.11 ms. | side project 14; walk report |
| memory | Real store recycles space behind the logical heap, proved invisible. | Built unproved; 2^32 handle end; waits for Handles proof. | VRN-RFC03-01; spike A2; P3 T1 |
| memory | Represent garbage moving as equality of heaps by univalence. | 55-line toy; may need a universe Rattle won't accept. | clean sheet C |
| primitives | A small regex engine with fuel that covers every regex in Base. | Waits for string rows; draft 4 counts PCRE rows missing. | notes VRN-RFC09-03 |
| primitives | Address numbers are made from object name and offset so replay is the same. | Waits for the first memory rows. | plan draft 3; O1h; bold |
| primitives | Keep a ledger of all foreign symbols of Base and use it to gate any new host call. | Base names 656 C functions; library by library. | notes VRN-RFC09-01; register Q11 |
| primitives | Load a method from the image only when first called. | Start-up cost unmeasured. | register Q10; D13 risks |
| proofs | A program logic for Julia programs with fuel bounds and frame laws. | Paths script covers current needs; draft 3 said if agents fail, logic comes first. | VRN-RFC11-01; P5 |
| proofs | Derive analyses from a store-bounded abstract machine. | May serve inference later. | study precedents aam10 |
| proofs | Prove lowering of function bodies before trusting Base lowered by us; today's theorem stops at the first function. | Draft 4 drops the work without saying, yet its second wave lowers all of Base. | P1; X2; P7; draft 3 Lowering by bodies |
| proofs | Record-update syntax for state setters before new fields arrive. | Main's specs still write full records. | VRN-RFC03-04; WU-011; S2 idea D |
| proofs | Reuse one method proof for two callers under another world, handler and heap, without opening the body. | Draft 4 lists it as kept; no work in any wave owns it. | draft 4 s2b, the study's law C |
| proofs | Stratified stop types so loop, function and limit stops are proved apart. | Consider when handlers add stop kinds. | VRN-TCB-04 |
| proofs | Strengthen lowering's theorem for programs that never end: today code printing nothing would satisfy it. | Hunt a counterexample first; the clause is "starved = Unit". | P1 s1 and session M4 |
| proofs | Transport facts proved on one representation to another by cubical paths. | Works for data layouts; engines use simulation instead. | DESIGN B7; S6; S8; P7 |
| proofs | Treat reading theorem statements as the bottleneck: give each new statement a second reader. | Proofs take minutes; the report names good statements, and someone reading them, as the limit. | night prove-base report |
| speed | Cut a parallel run and move it to another processor midway. | Position is a count per lane; needs a reason. | blocks theory 4 |
| speed | Encode Dest, registers and linked IR with inline caches as later tiers. | Horizon; keep state readable. | VRN-RFC10-03 |
| speed | Rerun only what changed: reuse results whose recorded reads are unchanged. | 77 times faster with known inputs; recording cost unmeasured. | lead 2; blocks theory 4 |
| speed | Run one program on many inputs at once (sweeps, fuzzing) with nothing to check. | Needs fast engine; kill under 4 times one lane. | blocks theory 3; P6; side project 8 |
| speed | Say each optimisation's cost contract: strict (fall back at limits) or sufficient-resources. | Plan's decode contract covers answers; cost contract not chosen. | study design/03, E6 |
| speed | Value in 16 bytes, copyable, with tag and word, for the fast engine. | Engine's own form, tied by decode; draft 4 asks if trees are fast enough. | P2 S5; open Q1 |
| tasks | Before promising race verdicts, count where Base's own task code races on purpose; over about twenty sinks it. | A kill test that no plan carries; also check how many real programs use locks or channels. | blind/clean-sheet.md decision 5 |
| tasks | Check whether switching only at synchronisation covers all behaviour with real threads. | Research question after tasks. | open O7; P4 C7 |
| tasks | Look for races in Julia's own Channel and lock code under every order. | Needs task switching; a guess that nobody has done it. | bold 2 |
| tasks | Probe in rc1 which state is per task before fixing the state's shape. | Cheap probes; do before tasks land. | S2 idea G; S5 |
| testing | A Julia oracle program set for each control feature (world, catch, finally). | Twelve small probes; reuse for handlers. | study lab probes |
| testing | Check in planted bugs with the theorem each must break. | Deferred; ideas go to crutcher/verne#1734; plant tool now on main. | VRN-RFC02-20; study E10, matrix; S2 idea C |
| testing | Compare with rc1 call by call, not only final output; output comparison missed two bugs in one night. | Kept by draft 4, owned by no work item. | study audit probes; draft 4 s2b |
| testing | Compare with rc1 statement by statement, not only final output, and accept a refusal only at the statement that needs it. | Draft 4 keeps it and says output comparison missed two errors in one night; no wave has it. | study lab audit probes; bunsen review; crutcher/verne#1103 |
| testing | Mutate spec and code together, so a dispatch witness and Julia oracle must catch it. | Planting deferred. | study E10, M30 |
| testing | Unrelated code, such as an unused method, must not change dispatch answers. | Stated as a theorem in D9 test. | processed metamorphic relations; X B6 |
| tools | Go back in a run, change a method, and go on as a new run from that moment. | World age gives it a meaning; editing a live frame has none. | P5 demonstration |

## Taken: in the plan, built, or on `main`

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Lower Julia's sort.jl, list what stops us, fix and repeat. | from-source session: main's 41 gaps (crutcher/verne#2076 to crutcher/verne#2093). | side project 2 |
| base | Run Julia's own test files as the yardstick, not only programs we chose. | 15 files: 21,075 passed, 7 failed on a borrowed kernel. | bold 4; B0; register A5 |
| base | Use Julia's documentation examples as a test set nobody chose. | 929 of 1,008. | kernel report |
| control | A raised value can be any Julia value; builtin errors are turned into real exception objects. | On spike; string error types still missing there. | VRN-RFC01-01; S4; study design/02 |
| control | Derive finally from the unwind design, with pending completion, and test each case against rc1. | Handlers session covers finally; record list is the checklist. | study E5; S8 #8; S5 #6 |
| control | Port try, catch and finally to main with lowering's try. | Wave 1. | plan handlers; crutcher/verne#1637 |
| control | Prove that stopping for input and resuming equals running on all the input, output delivered between. | P4 C3 asks session; kill test in draft 3. | S2 idea F; study E7, T; P4 C3 |
| control | Record requests and replies to replay a run exactly and test under simulation. | One log of replies; unlogged inputs checked by Q9. | processed itrees; P4; P5; S5 #9 |
| control | Restore the caller's code position before a returned value is stored. | Fixed on the spike; part of handoff. | VRN-RFC02-06; study design/01 |
| control | Waiting is a request and a typed reply in the step; a run is a function of its replies. | The definition asks and takes inputs. | P4 D1; VRN-RFC02-11; S8 #2; study design/04 |
| dispatch | One judge of which method wins, serving definition, engine and main. | Wave 1; main settles 31% of 5,588 choices, none wrong. | plan judge; register Q2 |
| dispatch | Replace rc1's method-choice rule by one that can be said in a sentence, counting differences. | judge session. | definition decision 2; Q2 |
| endings | A shipped run records a limit as such, not as an uncaught exception, and names it in the report. | endings session. | meaning decision 2; plan s3 |
| endings | A user's own throw(StackOverflowError()) must stay distinct from a limit that prints the same. | Separate type by design; shipped today they print alike (F29). | study design/02; F29 |
| endings | Limits have their own type that no handler can receive. | Draft 3 D3; in shipped code at wave 2. | P1 D4; S9; L; study option 2 |
| endings | Stop Julia cleanup after a limit but keep host cleanup, and say what a session may do after. | finally not run at a limit; differences to record as Refused. | study design/02; P4 D6; VRN-RFC01-01 |
| endings | Three separate groups of endings: Julia's own, the edge of the definition, the host's limits and failures. | Draft 4 s2; endings session wave 2. | D2; P1 D4; study design/02; choices D04 |
| engines | A call should hand over the function and arguments, not the callee's prepared frame. | Done in the new definition; open on main and never raised there, though cheap now and dear for every body replacement. | night meaning report; register M5 |
| engines | Build a proved interpreter of the definition itself, so one program both runs and is proved about. | Critical path of draft 4. | plan s4 |
| engines | Every engine signs one contract: a decode to the definition's state, whose steps are moves. | Contract proved; no real second engine has signed it. | plan s2; clean sheet; P1; S8 #3; study E6 |
| engines | Prefer the library's trees Rattle already uses over a tree of our own. | S10 used RattleTrees. | S6 point 6; S10 |
| gpu | A lane at its limit parks and is finished by the host, never a Julia error. | In the plan's honest-limit rule. | P6 T5; S7 rule 6 |
| gpu | Target PTX first, then wasm; not WGSL. | Plan. | P6 T2; S7 |
| limits | A limit a program may see is a logged input that the host throws in. | Draft 4 makes this the one way; differs from main. | clean sheet; plan 4b; register M1 |
| limits | Count the cells that waiting calls hold, not the number of calls. | 1.3 GB at 50,000 calls of 100 locals; host's business. | meaning decision 3; register F28; P3 |
| limits | Give the interpreter of the definition a collector, with its host unable to report an object dead while reachable. | Draft 4 now has a memory step in wave 2, but no kill test; draft 3's test for invented handles is gone. | definition DECISIONS 6; Collect.antt; P3 R4 |
| limits | No limit is part of the meaning; the host asks between moves and larger only turns stop into answer. | Proved for every between-move limit. | D3; P1; study E2; design/03 |
| limits | One budget for a whole run, shared through calls. | In the plan; crutcher/verne#664 open on main. | study D05; P1; crutcher/verne#664; S5; X2 |
| limits | Output under smaller limits is a prefix of output under larger ones. | output_grows proved on toy; prefix law in P1. | study R4; S9; M11 |
| limits | Parser and type depth limits should be told as limits, not syntax or Julia errors. | endings wave 2; crutcher/verne#1255 open. | VRN-RFC01-03; meaning report; F29; X |
| meaning | Choose one fixed answer where rc1 differs between machines (NaN bits, muladd, summation order), and list them. | Recommended in night reports; waits for a decision. | definition report; kernel report |
| meaning | Interaction trees are a view grown from the step, not the definition. | 108 lines over data against 137 over trees; trees used where one body stands for another. | P7; S6; S10; meaning report; study design/04 |
| meaning | Keep two laws apart: unthrown limits never change answers; once a host throws one in, only the same log repeats. | An RFC text that says only the first would be false. | METAPLAN draft 4 s2 item 3 |
| meaning | Lowered code, one statement a move, is what gives a program its meaning. | Register A1 holds; two sessions built on it. | open A1; study D01 |
| meaning | Name objects by task and count, not by heap length. | Decided in plan draft 3. | blocks theory; D8 |
| meaning | Say what two engines must agree on as what can be seen, not the whole process state. | Register M8, open towards main; contract proved on a branch. | P1 D2; loosened L7; study D07; S8 |
| meaning | State that asking a question about types changes nothing a program can see. | Register M7; a condition for tasks, blocks and replay. | X3; P2; D9; study E2 |
| meaning | The meaning of a program is one step on plain data: state and input give the next state. | The definition in draft 4; a second definition reached 204 of 204 on its kernel. | plan s2; clean sheet; study design/01 |
| meaning | The step reaches shared state only through a few request verbs, so order theorems hold once. | Draft 4's primitives are small programs over eight verbs. | blocks theory 5; D4; P4 |
| meaning | Type inference is an input to the definition, with a rule for which answers are legal. | Plan risk table; the image carries rc1's answers for now. | register Q5; kernel report |
| meaning | Values hold no printed names, only identities. | Register M6, open towards main. | X4; P3 D4; D7 |
| memory | Immutable values are shared, not copied, so lists are not quadratic. | Plan no-regret; register F20. | P3 D4; crutcher/verne#1725; D7 |
| memory | Numbers for objects are never reused, and the spec heap never collects. | Plan D8; crutcher/verne#945. | P3 D2; VRN-RFC03-01; study E4 |
| memory | Say the roots for each phase: saved frames, temporaries, pending values, output not yet sent. | P3 T theorems; handlers page lists excs as roots. | study E4; P3; S5 #5 |
| primitives | An image of lowered code, loadable with content hashes, instead of running the lowerer at start. | The night's kernel runs from a 145 MB image written by rc1. | clean sheet 3A; bold |
| primitives | Check every array bound even under @inbounds, and list this as a chosen difference from rc1. | Engines and proofs carry checks no other engine makes; the night decision is not in the register. | definition DECISIONS 10 |
| primitives | Constructors and typed assignments lower to plain calls with an atomic new. | Constructors done on main; typed locals unchecked. | VRN-RFC02-10; WU-014 |
| primitives | Fill the primitive table in parallel: one page of spec, code, proof and fuzzer per row. | Draft 4 wave 1 rows session; 128 of 438 missing. | bold move 3; plan rows session |
| primitives | Judge lowered methods by running them beside rc1's, not by matching statements. | Wave 2. | plan from-source |
| primitives | Loosen one-shared-step tests: fuzz each primitive against rc1 alone. | Every row has a fuzzer. | bold 1; definition report |
| primitives | Method entry runs a native row or Julia code, and no program can extend a native one. | Main decided the same shape (crutcher/verne#1996). | X1; D10 |
| primitives | No builtin may call the interpreter back; callbacks are Julia code or a last-act entry. | True today and main writes callback builtins in Julia; no automatic check. | VRN-RFC02-04; P4 D3; S1; S5 #4 |
| primitives | UTF-8 Char and Unicode category tables proved and checked fast. | Merged on main (crutcher/verne#1437, crutcher/verne#1902). | notes VRN-RFC09-02; STK-005 |
| primitives | Use main's proved BigInt and BigFloat crates for the GMP and MPFR rows. | Wave 1 rows. | plan rows; register Q11 |
| primitives | Write primitives as data in a small first-order language, so one proved evaluator runs them all and prints them as code. | In draft 4 and the register but missing from the inventory; stop if a row takes twice the lines or runs ten times slower. | METAPLAN draft 4; register Q14 |
| process | Before trees go further, prove one talking method under two hosts and a new question, over trees and data. | Scheduled with a stop rule: under a third of lines saved. | METAPLAN draft 4 s2b, Q12 |
| process | Judge interaction trees by a second effect and a second host, proving one talking method both over trees and over data. | No longer parked: draft 4 asks it, with a stop at under a third of lines saved. | study design/04; register Q12 |
| process | Keep a running list of side projects and leads with what each gave. | Kept. | side-projects |
| process | Log forecasts against results to learn how far to trust estimates. | Table kept. | open-questions; night reports |
| process | Move main's way: new work in new folders and crates, shared crates one at a time. | Draft 4. | plan s5 |
| process | Raise with crutcher the places where the design differs from main. | M1 to M10. | register main.md; plan d6 |
| process | Send RFC text for 01, 02 and 12 with wave 1. | Draft 4. | plan s4 |
| process | Write down the other road in case depth stays semantics. | Section 4b of draft 3. | red team 4; plan 4b |
| proofs | Keep the step total with no preconditions, and prove well-formed code and states separately. | Run laws then carry no side conditions; the definition answers every state. | formal verification page s5; master plan 1.4 |
| proofs | Move the proofs onto the definition's step with the path-lemma script. | Wave 1. | plan one-proof |
| proofs | Prove harder functions first: arrays, sort, Dict. | Wave 2. | plan arrays; B7 |
| proofs | Prove that a call never looks below its own frames for the new definition, before porting any proof. | The first step of porting; only the small proof kernel has it (Local). | METAPLAN draft 4 wave 1 |
| proofs | State the step without any fuel and prove splitting and more-fuel laws once, for any step function. | Draft 4's step has no fuel or depth, and one theorem covers all host limits. | formal verification page s2-s3; survey S2 X2 |
| proofs | State theorems as finite observations, not equations of trees. | Meaning work does this. | S10; P7 |
| speed | An optimised block that loops silently must not pass as finishing. | Both directions of agreement demanded. | study O2, M22 |
| speed | Print the loop graphs as Rattle code so values stay in registers. | Small session in wave 1; stop under 12 of 30. | plan print; register Q6; lanes |
| speed | Start programs five times faster than Julia. | Unmeasured goal. | plan categories |
| tasks | A race is a result; say nothing about what racy programs compute. | Adopted as claim; 37-line order theorem on a model. | clean sheet 5; bold; P5 |
| tasks | Every order of a program's tasks can be run and a failing order replayed. | Wave 2. | B6; P4; P5 flagship |
| tasks | Tasks are a wrapper around today's state: a switch swaps frames, cooperative, one thread. | Plan wave 2; no program has two threads yet. | P4 D4; VRN-RFC02-16; study D02; S5 |
| testing | Comparison with rc1 stands beside every theorem, since proved engines can agree with a wrong definition. | Gate rule; one in five red-team programs was wrong. | red team 6; study precedents; register A5 |
| testing | Count only what was seen to be right; no answer is not a pass. | Plan s6. | definition report |
| testing | Law that running out of fuel or unsupported can never be caught, planted before agreement is weakened. | Separate type makes it impossible to express. | S4; DESIGN corrections |
| testing | Metamorphic tests: pause at random, collect every move, raise limits, rename, inline; the print must not change. | It is not refused: the rules draft 4 keeps put these tests first; only one CI proposal was dropped. | draft 3 s6; loosened L8 |
| testing | Red teams that attack claims with new question shapes in every session. | Plan s6. | plan risks; night reports |
| testing | Run programs paused at random, collected every move or with larger limits and demand the same print. | Listed as the best tests. | plan draft 3; WU-017; study E4 |
| testing | Use an independent second selection oracle so a shared helper bug cannot fool both sides. | judge compares three implementations. | study E3, E10 |
| tools | A promise about the shipped binary for programs that never end: every byte written is what the program means. | No longer parked: it is one of the three tree sessions. | METAPLAN draft 4 s2b, Q13 |
| tools | Publish twenty Base functions with proofs beside a running program. | Flagship. | plan wave 3 |
| tools | Show a stepping machine running a bug as the first public demonstration. | Built as walk. | plan; P5 |
| tools | Walker moves to the definition's state and gets lines and scopes from lowering. | Wave 2. | plan walk-2 |
| types | Show that a question's answer is the same when the type store has grown. | D9 test; a condition for tasks and GPU. | O3; red team; P2 E5; X3 |

## Tried, with a result

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Script that says how many proved functions have the same lowered code after a Julia update. | 92.7% of methods same rc1 to nightly; 21 of 22 proved. | plan bump; C16; Q8 |
| control | After a host answers, the statement runs again; prove no effect or changed read can come before the ask. | A differing second request ends the run as undefined; meaning's page assumes a plain ask. Needs a law per asking row. | definition DECISIONS 7 |
| control | The new definition keeps each frame's whole body and makes no code store, so eval's thunks need no home. | P4's append-only store lost. | definition SHAPES.md |
| endings | A limit leaves a paused state the host can continue with more room. | A cut walk goes on after 'more N' as if given it from the start. | P1 D6; walk report; clean sheet |
| endings | Make limits catchable only by a classifier predicate over today's error type. | On spikes; laws missing; superseded by a separate type. | VRN-RFC01-01; study option 3 |
| engines | A compiled method may replace a Julia method if proved to mean the same. | One gcd in Rattle proved to return what Base's code returns. | bold move 2; D10; P2 |
| engines | A tree or coalgebra library with bind, handlers and laws as a user proof API. | Built on a toy; promotion needs a second effect to show savings. | study design/04 level B; S6; S9 |
| engines | An engine may run any other body that means the same at every call. | Proved on a research branch. | meaning report |
| engines | Calculate compiler and machine from the meaning (Bahr-Hutton), with loops and calls. | Works as a simulation, not an equation; about seven times the lines. | S6; S9; P7 |
| engines | Represent frames as one array with sizes, proved equal to the list by univalence. | Equivalence computes on a toy; carried 20,000 items. | S6; study E9 |
| gpu | Group lanes by place in the code so divergent recursion stays full. | 72% useful lanes against 5 to 16% with masks on CPU. | blocks theory 3; lead 1 |
| gpu | Same function on CPU and GPU gives the same bits under the reference profile. | Ten million inputs, one hash; translator matched 16 of 42 loops. | B5; P6; lead 1 |
| gpu | State that any fair interleaving of independent lanes gives each its own answer. | Proved on a model, 61 lines. | P6 theorem 1; S7 rule 10 |
| limits | A limit inside a primitive, asked before each verb, either does what the definition says or changes nothing. | Proved for every primitive at once; draft 4's own s2 table still calls it "a design, not a proof". | METAPLAN draft 4 s2b; register Q4, C17 |
| limits | More fuel or more call room never changes a run that didn't stop on that limit. | Proved on the research branch with method bodies; crutcher/verne#346 open on main. | S2 X1; S10; VRN-RFC02-03; study R1-R3; E1 |
| meaning | A run of a whole file is a finite look at one tree, under any step or call limit. | Proved on a research branch for both evaluators; not on main. | S10; red team 3; O1; meaning report |
| memory | A proof that each place has one owner or is only read means there is no race. | Proved for a model. | blocks theory Owned |
| memory | A saved run moves to another computer and goes on byte for byte. | Walk saves a run as one line of text and resumes. | P3 bold; P4 bold; study precedents; B2 |
| primitives | Count a primitive's verbs and cells so a host can bound one move; pure work inside a row stays uncounted. | The row says the counting theorem is open; Q4 is answered. | register Q4 |
| process | Hold the definition to what one person can read in two days; all hand-written parts take six to seven. | Draft 4 answers "yes, the core"; the original size test is not met for the whole. | blind/clean-sheet.md; night report on the definition |
| proofs | A lemma that a run never looks below its own frames. | Proved (Local). | study C; S2; clean sheet; prove-base Local |
| proofs | A script that lists every path of a call as lemmas the checker proves by computing. | Halved effort: 337 to 126 lines on gcd. | prove-base paths.py |
| proofs | Prove Base's own functions from rc1's lowered code, with agents. | 22 proved, 2 to 17 minutes each. | bold 2; prove-base; B7 |
| speed | A loop run as non-clashing lanes ends in the same state as in order, proved on the new definition's step. | "Not on Verne's step" is outdated for lanes that do not clash (not for guessing). | definition Lanes.antt, LANES.md |
| speed | Beat compiled Julia on ordinary numeric loops by running blocks of iterations. | Refuted for unseen loops: 6 of 30. | clean sheet 4; lead 1; B9 |
| speed | Exact counting of all outcomes of a small game beside simulation. | Monty Hall: 12 wins of 18 runs exactly. | side project 8; P5 |
| speed | Lanes are whole machine states, so loop bodies may call, recurse and throw. | Real for recursion, but 3 to 6 times slower than compiled C on light bodies. | lead 1; P6 |
| speed | One frame holds a block of calls when reachable code writes nothing. | Proved for a model; 4 to 6 times faster than stacks per lane. | blocks numbers; lanes |
| speed | Proving one vector instruction of a block engine costs 15 to 21 lines, within the 60-line limit. | Not parked: done for six instructions, on a copy that casts lane by lane. | night lanes report |
| tasks | Two threads' moves that touch nothing in common change places, proved on the new definition's own step. | No longer only a model; a program still cannot start a thread. | definition Moves.antt, TwoThreads.antt |
| tools | Export a walk as one web page with a slider. | Done in the walk. | side project 9 |
| tools | Name a saved run by source, replies and position, replayed; a state dump is only a cache. | The walker prints both forms; the address was 356 characters. No format of values to freeze. | P5 D1 |
| tools | verne walk: step backwards, find who last changed a field, share the moment as one line. | Works unproved; two red team rounds; third attack planned. | P4; P5; walk report; side project 7 |

## Refused, with the reason

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Write Julia's library by hand as a prelude. | Base runs as data. | X1; draft 2; register A2 |
| control | Keep two places a result can go; splatting from a user iterator is Julia code, not a third kind. | Extra continuation kind turned down. | VRN-RFC02-13; P4 D3 |
| control | Track which side is to blame when a host reply breaks its contract. | No use beyond typed replies; overstated source. | bunsen review |
| engines | Execute a generic runtime tree through a continuation queue. | Allocation and ownership cost; RattleTrees are for specs only. | study design/04 level D |
| engines | Never write our own JIT or x86 code generator. | Rattle's verified backend exists; Rattle stays unforked. | clean sheet 5; bold 5 |
| engines | Quotient trees by silent steps, or use choice or guarded trees. | No monad without choice; nothing needs them yet. | S6; S8; P7 refusals |
| limits | Keep depth in the semantics as Julia's catchable StackOverflowError. | A caught limit makes answers differ with the limit (proved counterexample). | main decision; red team 4; P1 D3 |
| limits | Keep one budget per top-level statement, with a separate file-wide counter for shared hosts. | Plan picks one budget per run. | study D05 |
| meaning | Weigh the source-tree evaluator as the reference instead of lowered code. | Lowered code chosen; tools needing the tree would reopen it. | open A1; P1; VRN-RFC04-01 |
| other | Close presubmit's smoke blind spots for generator tools. | Mostly wrong when checked. | VRN-CI-01; WU-004 |
| process | Acceptance gates with disconfirming cases and a results ledger before adopting. | Superseded by kill tests with forecasts in the plan. | study adoption G0-G8; ADR template |
| proofs | Heap separation logic for programs. | Stable handles and one locality lemma instead. | S8 #5 |
| proofs | Step-indexed or coinductive semantics, graded cost monads, equality saturation. | Clocked function suffices; no verified payoff found. | S8 s9 |
| tasks | Model task interleaving with choice trees. | Choice trees refused; a schedule is an input list. | processed itrees; S8 |
| testing | Sweep the streaming chunk size and check output is unchanged. | Chunk invariance already proved (dropped). | VRN-AUDIT-01 |

## Overtaken by today's code

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| engines | Decide whether an engine shares the reference's values; converting at each unknown statement measured quadratic. | Draft 4 s6 now allows flat words plus decode, without saying this reverses the pick or meets the measurement. | red team 1 (272 ms against 29 us); kernel shapes page |
| engines | Put an explicit stack in the code only, keeping a recursive account of method meaning. | The definition is already an explicit-stack step. | study precedents alternatives |
| limits | Drop the 1 GiB thread and call-frame bytes, which unlocks wasm without threads. | The recursion, parser and lowerer still recurse. | VRN-RFC02-07, -15; VRN-RFC12-03 |
| meaning | Keep exact agreement of recursion and machine as a lemma, off the product path. | Draft 4's definition has one step; main keeps exact agreement itself. | P1 D7; open A4 |
| meaning | Treat lowered-code well-formedness as a check when code is loaded, not a theorem about lowering. | Main is proving lowering's output well formed (crutcher/verne#2035). | open Q4; P2; X6 |
| memory | Make a second kind of heap object for arrays, decided before the first array code. | Draft 4 takes Base's Memory; main has its own array design. | P3 D7 |
| other | Only count a lowering statement as matching if its operand's statement matched. | crutcher/verne#1615 closed. | VRN-CI-06; WU-001 |

## Real, but another RFC's or `main`'s work

| Topic | Idea | Why, or what came of it | From |
|---|---|---|---|
| base | Decide the pow rounding quirk before float powers land. | crutcher/verne#917, crutcher/verne#793 open; Julia patches. | VRN-RFC08-02; DEC-003 |
| base | Treat type hashing that depends on the build as a relation. | RFC 08. | VRN-RFC08-03 |
| control | Carry macro hygiene as a layer number beside the source span. | RFC 07. | notes VRN-RFC07-03 |
| control | Keep the last few dropped tail calls for backtraces. | RFC 13 on main. | S3 RFC 13 |
| control | Macro expansion is ordinary evaluation in the world at statement start. | RFC 07. | notes VRN-RFC07-01 |
| dispatch | Cache the store bound and hide the type store behind a struct. | types work on main; crutcher/verne#1105 open. | VRN-PERF-01, -02; WU-003 |
| dispatch | Count store growth from failed union branches and add missing constructors. | RFC 05. | notes VRN-RFC05-05 |
| dispatch | Dispatch constructors on the declaration held by the type value, and give globals a world. | crutcher/verne#1051 open. | VRN-RFC07-02; DEC-004 |
| dispatch | Fix the exponential subtype cost on nested Type. | crutcher/verne#1197 open. | VRN-PERF-03; WU-002 |
| dispatch | Give main's subtype search a real no, with type intersection. | Main's types work (crutcher/verne#1231). | recorded questions; bold; VRN-RFC05-01 |
| dispatch | Index globals, types and methods per function so call cost doesn't grow with program size. | Main speed work. | VRN-RFC10-02; crutcher/verne#1175; F26 |
| dispatch | Keep applicability, static parameter binding and specificity separate so no value is invented. | RFC 05; crutcher/verne#1234 open. | notes VRN-RFC05-04; DEC-001 |
| dispatch | Return give-up where the diagonal rule differs for abstract tuples. | RFC 05. | notes VRN-RFC05-03 |
| endings | Failed writes, such as a full disk or broken pipe, must be said and modelled. | Filed as crutcher/verne#958: exit 1 with no message. | red team 6; study design/02, E7 |
| endings | State that one program's error text contract is exact, and positions are checked by statement in difftest. | Testing on main; crutcher/verne#1103 open. | VRN-AUDIT-01; WU-017; VRN-RFC01-03 |
| engines | Passes over IR live in a stage of their own, apart from lowering. | RFC 13, main. | S3 RFC 13; X U7 |
| engines | Replace tail calls only where no handler is active, as an environment option off by default. | RFC 13 on main. | S3 RFC 13; study choices |
| limits | Re-measure assumed native frame sizes when the optimiser level changes. | RFC 12 upkeep on main. | VRN-RFC12-03 |
| meaning | Extend lowering's theorem into function bodies and calls, where most conformance programs now escape it. | RFC 04 and main; the 54% figure is unchecked. | X2; VRN-RFC04-02; TCB-03; WU-008; P1 |
| meaning | Give each place where Julia may vary a named class: exact, profile, relation, any or refused. | RFC 08; main has ADR 0008. | notes VRN-RFC08-01; study choices; L2; S3 |
| meaning | Make the whole-file staged runner the reference for a program, with a whole-program lowering theorem. | RFC 04; main's lowering work owns it. | notes VRN-RFC04-01 |
| other | Coordinate the Julia 1.14 patches and keep our dispatch order-independent. | Julia patch work. | VRN-JL-01, -05; upstream review |
| other | Fix labelled break and break in loop conditions. | crutcher/verne#962 open. | VRN-RFC11-02 |
| other | Fix small tooling defects in bench, fuzz and ship scripts. | crutcher/verne#1097 and crutcher/verne#1108 closed; crutcher/verne#1107 open. | VRN-CI-05; WU-006 |
| other | Guard probe tools: clean Julia environment and never execute the probed source. | CI-02 handled by crutcher/verne#1524; CI-03 dropped as deliberate. | VRN-CI-02, -03; WU-007 |
| other | Keep Julia's leaked error text until rc2, and reject bad constructors. | Julia patch work and main. | VRN-JL-02, -03, -04 |
| other | Limit inferred types to Julia's three-method heuristic. | RFC 06. | VRN-RFC06-02 |
| other | Measure how often generated programs really enter method bodies. | Testing on main. | VRN-RFC04-04 |
| other | Read type names in signatures in source order. | crutcher/verne#1614 open. | VRN-RFC04-06 |
| other | Stage 0 inference seam that refuses honestly, with concrete Vector types for M8. | RFC 06; main's M8 design differs. | VRN-RFC06-01, -03 |
| proofs | Require every crate to carry a ledger row, checked in presubmit. | crutcher/verne#1096 open. | VRN-CI-04; WU-005 |
| proofs | Split the machine out of eval and factor the move to keep rebuilds fast. | crutcher/verne#795 open on main. | VRN-RFC02-09; WU-012; crutcher/verne#795 |
| speed | Land the speed stack before anything else about speed. | crutcher/verne#1179 open on main. | S1; VRN-RFC10-01; STK-002 |
| testing | Keep false claims as files the proof checker must refuse, so a specification can't quietly become vacuous. | Filed on main. Relevant because an engine whose decode does all the work already passes the contract. | ledger page RFC 11; crutcher/verne#1035 |
| tools | Infer array shapes and ranks with an exact integer solver. | RFC 06. | VRN-RFC06-04; bunsen |
| tools | Keep one-command loop proof about a user's program under a normal build target. | RFC 11. | VRN-RFC11-01, -04 |
| types | Let a where variable stand for a value in the subtype spec. | Filed crutcher/verne#1823. | O1m; register F25 |
