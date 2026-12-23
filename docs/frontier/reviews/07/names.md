# `List ℕ` lines of lower/specs at 1bde1a2

A: identifier before resolution, variable. B: identifier before resolution, type/function name. C: never-resolved symbol.
D: after resolution, global/display/builtin name, or not a name. `+` = mixed; `?` = unsure.
Reproduce: `grep -n 'List ℕ' lower/specs/{Desugar,Scopes,Lower,Reval,Run}.antt`

## lower/specs/Desugar.antt

| line | class | list of names? | note | text |
|---|---|---|---|---|
| 26 | B |  | PType: type names | `tname : List ℕ → PType` |
| 28 | B | yes | PType: type names | `tcurly : List ℕ → List (List ℕ) → PType` |
| 32 | B |  | PType: type names | `tva : List ℕ → PType` |
| 37 | A |  | Core constructor, variable | `ref : List ℕ → Core` |
| 39 | C |  | quoted symbol | `quoted : List ℕ → Core` |
| 41 | C |  | operator head text | `named : List ℕ → Core` |
| 45 | A |  | Core constructor, variable | `assign : List ℕ → Span → Core → Core` |
| 47 | A |  | Core constructor, variable | `decl_local : List ℕ → Core` |
| 48 | A |  | Core constructor, variable | `decl_global : List ℕ → Core` |
| 53 | A |  | Core constructor, variable | `let_in : Kind → List ℕ → Core → Core → Core` |
| 58 | A |  | Core constructor, variable | `next_elem : List ℕ → Core` |
| 60 | A |  | Core constructor, variable | `next_outer : List ℕ → Core` |
| 74 | B |  | function name | `fn_decl : List ℕ → Core` |
| 77 | B |  | function name | `method : List ℕ → ℕ → Core → Core → Core` |
| 79 | A |  | param name (its PType holds type names) | `param : List ℕ → Option PType → Core` |
| 82 | B |  | type and supertype names | `type_decl : List ℕ → Option (List ℕ) → Core` |
| 86 | B+C | yes | struct + supertype names; field names | `struct_decl : ℕ → List ℕ → Option (List ℕ) → Bool → List (List ℕ) → List (Option PType) → Core` |
| 108 | C |  | op_of: operator text (its result is later read with ref) | `abbrev pub op_of : List ℕ → List ℕ` |
| 112 | A |  | helper over variable names | `abbrev pub spec_var : Expr → List ℕ` |
| 132 | A |  | helper over variable names | `abbrev pub mk : Bool → List ℕ → Core` |
| 157 | A | yes | helper over variable names | `abbrev pub pnames : Core → List (List ℕ)` |
| 163 | A | yes | helper over variable names | `abbrev pub decl_all : (List ℕ → Core) → List (List ℕ) → Core` |
| 169 | A |  | helper over variable names | `abbrev pub decl1 : (Expr → Core) → (List ℕ → Core) → Expr → Core` |
| 178 | A |  | helper over variable names | `abbrev pub decls : (Expr → Core) → (List ℕ → Core) → List Expr → Core` |
| 206 | A |  | helper over variable names | `abbrev pub takes : List ℕ → Core → Core` |
| 231 | A | yes | helper over variable names | `abbrev pub spec_names : (Expr → Core) → Expr → List (List ℕ)` |
| 234 | A | yes | helper over variable names | `abbrev pub copies : List (List ℕ) → Core → Core` |
| 239 | A | yes | helper over variable names | `abbrev pub fors : (Expr → Core) → Bool → List Expr → List (List ℕ) → Core → Core` |
| 263 | B | yes | curly head / parameters (type names) | `abbrev pub sym_names : List (List ℕ) → List Expr → Option (List (List ℕ))` |
| 270 | B |  | curly head / parameters (type names) | `abbrev pub curly_ok : List ℕ → ℕ → Bool` |
| 337 | A |  | parameter names (Scan) | `abbrev pub pair_of : Core → Option (List ℕ × Option PType)` |
| 344 | A | yes | parameter names (Scan) | `Scan = List (List ℕ × Option PType) × List (List ℕ × Option PType × Expr) × Bool` |
| 361 | A |  | parameter names (Scan) | `abbrev pub req_param : List ℕ × Option PType → Core` |
| 364 | A |  | parameter names (Scan) | `abbrev pub opt_param : List ℕ × Option PType × Expr → Core` |
| 368 | A | yes | parameter names (Scan) | `abbrev pub signature : List (List ℕ × Option PType) → List (List ℕ × Option PType × Expr) → Core` |
| 376 | A+B | yes | function name; parameter names | `abbrev pub self_call : List ℕ → List (List ℕ × Option PType) → List (List ℕ × Option PType × Expr) → Core` |
| 381 | A | yes | parameter names (Scan) | `abbrev pub fill : (Expr → Core) → ℕ → List (List ℕ × Option PType × Expr) → Core → Core` |
| 387 | A+B | yes | function name; parameter lists | `abbrev pub methods_split : (Expr → Core) → List ℕ → ℕ → List (List ℕ × Option PType)` |
| 388 | A | yes | parameter lists (continuation of methods_split) | `→ List (List ℕ × Option PType × Expr) → List (List ℕ × Option PType × Expr) → List (List ℕ × Option PType × Expr) → Core → Core` |
| 396 | B |  | function name | `abbrev pub defaults_def : (Expr → Core) → List ℕ → ℕ → List Expr → Core → Core` |
| 466 | C | yes | keyword names (498 also field names) | `abbrev pub entry_name : Expr → List (List ℕ)` |
| 471 | C | yes | keyword names (498 also field names) | `abbrev pub entry_names : List Expr → List (List ℕ)` |
| 476 | C | yes | keyword names (498 also field names) | `abbrev pub block_names : Expr × List Expr → List (List ℕ)` |
| 481 | C |  | keyword names (498 also field names) | `abbrev pub kw_name_of : Expr → Option (List ℕ)` |
| 486 | C | yes | keyword names (498 also field names) | `abbrev pub arg_names : Expr → List (List ℕ)` |
| 489 | C | yes | keyword names (498 also field names) | `abbrev pub names_of : List Expr → List (List ℕ)` |
| 494 | A+C | yes | mem: destructure pattern names (first_assign) and keyword/field names (has_dup) | `abbrev pub mem : List ℕ → List (List ℕ) → Bool` |
| 498 | C | yes | keyword names (498 also field names) | `abbrev pub has_dup : List (List ℕ) → Bool` |
| 504 | B |  | type_sig: name and supertype | `abbrev pub sig_shape : Expr → List Expr → Option (List ℕ × Option (List ℕ))` |
| 509 | B |  | type_sig: name and supertype | `abbrev pub type_sig : Expr → Option (List ℕ × Option (List ℕ))` |
| 518 | C |  | field names (PType on the line carries type names through the alias) | `abbrev pub field_shape : Expr → List Expr → Option (List ℕ × Option PType)` |
| 524 | C |  | field names (PType on the line carries type names through the alias) | `abbrev pub field_of : Expr → Option (List ℕ × Option PType)` |
| 528 | C | yes | field names (PType on the line carries type names through the alias) | `abbrev pub fields_of : List (List ℕ) → List (Option PType) → List Expr → Option (List (List ℕ) × List (Option PType))` |
| 536 | C | yes | field names (PType on the line carries type names through the alias) | `abbrev pub struct_body : Expr → List Expr → Option (List (List ℕ) × List (Option PType))` |
| 541 | B+C | yes | struct + supertype names; field names | `abbrev pub struct_parts : ℕ → Bool → Option (List ℕ × Option (List ℕ)) → Option (List (List ℕ) × List (Option PType)) → Core` |
| 545 | C | yes | field names (PType on the line carries type names through the alias) | `abbrev pub struct_fields : Expr → Option (List (List ℕ) × List (Option PType))` |
| 586 | A+C |  | object variable; field name | `abbrev pub name_getter : Core → Option (List ℕ × List ℕ)` |
| 592 | A+C |  | operator text; object variable; field name | `abbrev pub field_update : List ℕ → List ℕ → List ℕ → Core → Core` |

## lower/specs/Scopes.antt

| line | class | list of names? | note | text |
|---|---|---|---|---|
| 33 | A+D | yes | has: compares param names (first_dup) and also tests known globals (open_assigned) | `abbrev pub has : List (List ℕ) → List ℕ → Bool` |
| 43 | A | yes |  | `pub assigned : List (List ℕ)` |
| 44 | A | yes |  | `pub decls : List (List ℕ × Bool)` |
| 75 | A | yes |  | `pub binds : List (List ℕ × Bound)` |
| 77 | A | yes |  | `abbrev pub in_frame : List (List ℕ × Bound) → List ℕ → Option Bound` |
| 82 | A |  |  | `abbrev pub lookup : List Frame → List ℕ → Option Bound` |
| 88 | A |  |  | `abbrev pub top_global : List Frame → List ℕ → Bool` |
| 99 | C |  |  | `r_quoted : List ℕ → Res` |
| 101 | C |  |  | `r_named : List ℕ → Res` |
| 106 | D |  | global names in Res | `global : List ℕ → Res` |
| 108 | D |  | global names in Res | `set_global : List ℕ → Res → Res` |
| 110 | D |  | binding ids, not names | `block : List ℕ → Res → Res` |
| 117 | D |  | global names in Res | `take_global : List ℕ → Res` |
| 127 | D |  | global names in Res | `r_fn_decl : List ℕ → Res` |
| 130 | D |  | global type names | `r_type_decl : List ℕ → Option (List ℕ) → Res` |
| 133 | D+C | yes | global names; field names | `r_struct_decl : ℕ → List ℕ → Option (List ℕ) → Bool → List (List ℕ) → List (Option PType) → Res` |
| 136 | D+C | yes | global name; field names | `r_new : List ℕ → List (List ℕ) → List Bool → Res` |
| 140 | D | yes | function and binding display names | `r_method : List ℕ → ℕ → List (List ℕ) → List (Option PType) → Res → Res` |
| 160 | D |  | display name in an error | `conflict : Bool → List ℕ → Error` |
| 170 | D |  | display name in an error | `dup_param : List ℕ → Error` |
| 175 | D | yes | display names | `pub names : List (List ℕ)` |
| 176 | D | yes | display names | `pub warns : List (List ℕ × Option Span)` |
| 185 | D? |  | takes the name that State displays; callers pass a pre-resolution name | `abbrev pub fresh : State → List ℕ → State` |
| 188 | D? |  | takes the name that State displays; callers pass a pre-resolution name | `abbrev pub warn : State → List ℕ → Option Span → State` |
| 193 | A | yes |  | `pub binds : List (List ℕ × Bound)` |
| 194 | D |  | binding ids, not names | `pub ids : List ℕ` |
| 199 | A | yes |  | `abbrev pub open_decls : List (List ℕ × Bool) → Opening → Opening` |
| 219 | A |  |  | `abbrev pub first_assign : List ℕ → Core → Option Span` |
| 229 | A |  | new_local: the name goes into binds (A) and into State.names/warns (D) | `abbrev pub new_local : Bool → List ℕ → Option Span → Opening → Opening` |
| 237 | A+D | yes | known globals are D; assigned / def / parameter names are A; ids are not names | `abbrev pub open_assigned : List (List ℕ) → List Frame → Bool → Bool → Core → List (List ℕ) → Opening → Opening` |
| 255 | A | yes |  | `abbrev pub def_decl : Option (List ℕ) → List (List ℕ × Bool)` |
| 259 | A+D | yes | known globals are D; assigned / def / parameter names are A; ids are not names | `abbrev pub open_block : List (List ℕ) → List Frame → Bool → Bool → Option (List ℕ) → Direct → Core → State → Frame × List ℕ × State` |
| 272 | A |  |  | `abbrev pub read : List Frame → List ℕ → Res` |
| 275 | A |  |  | `abbrev pub write : List Frame → List ℕ → Res → Res` |
| 293 | A | yes |  | `abbrev pub outers : Core → List (List ℕ)` |
| 304 | A | yes |  | `abbrev pub check_outers : List Frame → List (List ℕ) → State → State` |
| 365 | A | yes |  | `abbrev pub params : Core → Option (List (List ℕ) × List (Option PType))` |
| 371 | A | yes |  | `abbrev pub first_dup : List (List ℕ) → Option (List ℕ)` |
| 376 | A | yes |  | `abbrev pub param_binds : ℕ → List (List ℕ) → List (List ℕ × Bound)` |
| 384 | A+D | yes | known globals are D; assigned / def / parameter names are A; ids are not names | `abbrev pub open_method : List (List ℕ) → List Frame → List (List ℕ) → Direct → Core → State → Frame × List ℕ × State` |
| 393 | D | yes | known globals (and ids) | `abbrev pub method_open : List (List ℕ) → List Frame → Core → Core → State → Option (Frame × List ℕ × State × List (Option PType))` |
| 403 | D | yes | known globals (and ids) | `abbrev pub res : List (List ℕ) → List Frame → Bool → Core → State → Res × State` |
| 464 | D | yes | known globals (and ids) | `abbrev pub resolve : List (List ℕ) → Core → Res × State` |

## lower/specs/Lower.antt

| line | class | list of names? | note | text |
|---|---|---|---|---|
| 62 | D | yes | slot display names | `pub names : List (List ℕ)` |
| 140 | D |  | binding ids, not names | `abbrev pub newvars : List ℕ → Build → Build` |
| 269 | D |  | global callee | `abbrev pub kw_node : (Ctx → Res → Build → LOperand × Build) → Ctx → List ℕ → List CallArg → Build → LOperand × Build` |
| 344 | D |  | builtin name | `abbrev pub index_end : List ℕ → LOperand → Ctx → Build → LOperand × Build` |
| 349 | D |  | global name | `abbrev pub read_global : List ℕ → Ctx → Build → LOperand × Build` |
| 625 | D |  |  | `abbrev pub declared : List ℕ → Build → Build` |
| 629 | D |  |  | `abbrev pub fn_decl_node : List ℕ → Build → LOperand × Build` |
| 635 | D |  |  | `abbrev pub sup_operand : Option (List ℕ) → LOperand` |
| 639 | D |  |  | `abbrev pub type_decl_node : List ℕ → Option (List ℕ) → Build → LOperand × Build` |
| 643 | D | yes |  | `abbrev pub method_def : List ℕ → ℕ → List (List ℕ) → List (Option PType) → Res → Build → Build` |
| 653 | D+C | yes | global struct name; field names | `abbrev pub new_fields : List ℕ → ℕ → ℕ → List (List ℕ) → List Bool → Build → List LOperand × Build` |
| 681 | D+C | yes | global struct name; field names | `abbrev pub struct_decl_node : ℕ → List ℕ → Option (List ℕ) → Bool → List (List ℕ) → List (Option PType) → Build → LOperand × Build` |
| 690 | D | yes |  | `abbrev pub method_built : List ℕ → ℕ → List (List ℕ) → List (Option PType) → Res → Build → LOperand × Build` |
| 695 | D | yes |  | `abbrev pub method_node : List ℕ → ℕ → List (List ℕ) → List (Option PType) → Res → Build → LOperand × Build` |
| 733 | D | yes |  | `abbrev pub lower_build : List (List ℕ) → ℕ → Res → Build` |
| 739 | D | yes |  | `abbrev pub linear_of : List (List ℕ) → ℕ → Bool → Option ℕ → Build → Linear` |
| 743 | D | yes |  | `abbrev pub lower_at : List (List ℕ) → ℕ → Res → Linear` |
| 746 | D | yes |  | `abbrev pub defs_at : List (List ℕ) → ℕ → Res → List Def` |
| 753 | D | yes |  | `abbrev pub lower : List (List ℕ) → Res → Linear` |

## lower/specs/Reval.antt

| line | class | list of names? | note | text |
|---|---|---|---|---|
| 118 | D | yes | slot display names | `pub names : List (List ℕ)` |
| 153 | D |  | builtin name | `abbrev pub invoke_r : List ℕ → List Value → RState → Flow × RState` |
| 200 | D |  | builtin name | `abbrev pub call_vals : List ℕ → Vals × RState → Flow × RState` |
| 266 | D |  | global callee name | `abbrev pub kw_fin : List ℕ → Vals → RState → Flow × RState` |
| 269 | D |  | global callee name | `abbrev pub kw_tup : (RCtx → Res → RState → Flow × RState) → RCtx → List ℕ → List RArg → Flow → RState → Flow × RState` |
| 272 | D |  | global callee name | `abbrev pub kw_blk : (RCtx → Res → RState → Flow × RState) → RCtx → List ℕ → List RArg → List Value → Vals → RState → Flow × RState` |
| 275 | D |  | global callee name | `abbrev pub kw_key : (RCtx → Res → RState → Flow × RState) → RCtx → List ℕ → List CallArg → List RArg → Vals → RState → Flow × RState` |
| 278 | D |  | global callee name | `abbrev pub kw_prep : (RCtx → Res → RState → Flow × RState) → RCtx → List ℕ → List CallArg → Prep → RState → Flow × RState` |
| 281 | D |  | global callee name | `abbrev pub kw_r : (RCtx → Res → RState → Flow × RState) → RCtx → List ℕ → List CallArg → RState → Flow × RState` |
| 339 | D |  | builtin name | `abbrev pub index_end_r : List ℕ → Value → RCtx → RState → Flow × RState` |
| 343 | D |  | global name | `abbrev pub global_r : List ℕ → RCtx → RState → Flow × RState` |
| 477 | D |  | binding ids, not names | `abbrev pub undefine : List ℕ → RState → RState` |
| 485 | D |  | global name | `abbrev pub store_global : List ℕ → Value → RState → Flow × RState` |

## lower/specs/Run.antt

| line | class | list of names? | note | text |
|---|---|---|---|---|
| 46 | D | yes | known globals | `abbrev pub names : List Global → List (List ℕ)` |
| 57 | D | yes | known globals | `abbrev pub lower_stmt : List (List ℕ) → ℕ → a.Expr → Result CodeInfo Error` |
| 69 | D | yes | known globals | `abbrev pub stmt_bodies : List (List ℕ) → ℕ → a.Expr → List CodeInfo` |
| 76 | D | yes | known globals; warning names | `abbrev pub stmt_warns : List (List ℕ) → a.Expr → List (List ℕ × Option a.Span)` |
| 80 | D | yes | warning names | `abbrev pub logs_of : List (List ℕ × Option a.Span) → List Event` |

## Summary

| file | lines | A | B | A+B | A+C | B+C | A+D | C | D, D+C, D? | A or B (any mix) |
|---|---|---|---|---|---|---|---|---|---|---|
| Desugar | 58 | 25 | 11 | 2 | 3 | 2 | 0 | 15 | 0 | 43 |
| Scopes | 43 | 18 | 0 | 0 | 0 | 0 | 4 | 2 | 19 | 22 |
| Lower | 19 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 19 | 0 |
| Reval | 13 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 13 | 0 |
| Run | 5 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | 0 |
