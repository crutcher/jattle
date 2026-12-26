// Run each sample in a fresh reference process. Bound the silent wait and
// send SIGINT only to the file that announces it is ready for the signal.
import { join } from "node:path";
const julia = process.env.JULIA ?? join(process.env.HOME!, ".local/opt/julia-1.14.0-rc1/bin/julia");
const command = [julia, "-O1", "--startup-file=no", "--threads=1"];
const here = import.meta.dir;
const env = { ...process.env, TMPDIR: process.env.EVAL_WORK ?? process.env.TMPDIR };

async function probe(label: string, args: string[], action?: "interrupt" | "bound") {
  const child = Bun.spawn([...command, ...args], { cwd: here, env, stdin: "ignore", stdout: "pipe", stderr: "pipe" });
  let timedOut = false;
  const deadline = setTimeout(() => { timedOut = true; child.kill("SIGKILL"); }, 15000);
  const err = new Response(child.stderr).text();
  let sent = false, out = "";
  try {
    for await (const bytes of child.stdout) {
      out += new TextDecoder().decode(bytes);
      if (action && !sent && out.includes("ready\n")) {
        await Bun.sleep(action === "bound" ? 1500 : 500);
        if (child.exitCode === null && child.signalCode === null) {
          child.kill(action === "bound" ? "SIGKILL" : "SIGINT");
          sent = true;
        }
      }
    }
    const code = await child.exited;
    const diagnostic = await err;
    const status = child.signalCode ?? String(code);
    console.log(label, JSON.stringify(out.trim()), status, diagnostic ? "(stderr)" : "");
    if (timedOut || (action && !sent) || (action === "bound" ? status !== "SIGKILL"
       : label === "file" ? !["SIGINT", "130"].includes(status) : code !== 0)) {
      throw Error(label + " unexpected exit " + status);
    }
  } finally {
    clearTimeout(deadline);
    if (child.exitCode === null && child.signalCode === null) child.kill("SIGKILL");
    await child.exited;
  }
}

const expr = "include(ARGS[1]); println(Base.invokelatest(getfield(Main,Symbol(ARGS[2]))))";
for (const id of ["t001", "t002", "t003", "t004", "t005", "t006", "t007", "t008", "t010", "t011"]) {
  const dir = id === "t008" ? "choices" : id === "t010" ? "undefined" : "same";
  await probe(id, ["-e", expr, dir + "/" + id + ".jl", id]);
}
await probe("world", ["-e", expr, "same/world.jl", "world"]);
await probe("t009", ["-e", 'include("same/t009.jl"); println("ready"); flush(stdout); println(t009())'], "bound");
await probe("file", ["choices/signal.jl"], "interrupt");
await probe("catch", ["choices/signal.jl", "catch"], "interrupt");
