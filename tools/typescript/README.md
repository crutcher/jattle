# tools/typescript

No TypeScript tool exists yet. This page is the convention the first one follows, so that the
presubmit builds and tests it from day one.

- **One package:** `tools/typescript/package.json`, with `"type": "module"`, a `tsconfig.json` set to
  `"strict": true`, and Node 22, the version installed here.
- **Shared code:** `tools/typescript/lib/`. The tools live in `tools/typescript/src/NAME.ts`, each with
  `src/NAME.test.ts` beside it, run by Node's own runner (`node --test`). Avoid dependencies where the
  standard library does; any that are needed go in `package.json`, with the lockfile committed.
- **`npm test`** type-checks (`tsc --noEmit`) and runs the tests. `tools/shell/presubmit.sh` runs it
  among the static checks whenever `package.json` exists. `node_modules/` is git-ignored.
- **Running a tool:** from the repository's root, as `npx --prefix tools/typescript tsx src/NAME.ts`,
  or compiled to `dist/` (ignored too). Write its usage at the top of the file, as the Python tools'
  docstrings do, and add a row for it to `tools/README.md`.
