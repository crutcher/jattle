// What whoever calls this may use: the machine's, or less if it runs in a control group (a systemd scope, a container) with a quota.
import { existsSync, readFileSync } from "node:fs";

const read = (path: string) => { try { return readFileSync(path, "utf8").trim(); } catch { return ""; } };

// Its own group and all above it, since each of them may have a limit. Version 2 of control groups only
function groups() {
  const root = "/sys/fs/cgroup", own = read("/proc/self/cgroup").match(/^0::(\/.*)$/m)?.[1] ?? "/", all = [root];
  for (const part of own.split("/").filter(Boolean)) all.push(all.at(-1)! + "/" + part);
  return all.filter(d => existsSync(d));
}

/** The CPUs that it may use at once: those that `nproc` counts, or the smallest quota. Some versions of `nproc` know of the quota too. */
export function cpus() {
  const quotas = groups().map(d => read(d + "/cpu.max").split(" ").map(Number)).filter(([most]) => most! > 0).map(([most, period]) => most! / period!);
  const quota = Math.min(...quotas), machine = Number(Bun.spawnSync(["nproc"]).stdout.toString()) || 1;
  return { count: Math.max(1, Math.floor(Math.min(quota, machine))), quota: quota <= machine };
}

/** The gigabytes that it could still take: what the machine has, or the least that a group has left. What only caches files can be given back, so it isn't counted as used. */
export function gigabytes() {
  let least = Number(read("/proc/meminfo").match(/MemAvailable:\s+(\d+)/)?.[1] ?? Infinity) * 1024, capped = false;
  for (const d of groups()) {
    const most = Number(read(d + "/memory.max") || NaN), stat = read(d + "/memory.stat");      // "max" is no number
    if (!(most > 0)) continue;
    const files = [...stat.matchAll(/^(?:in)?active_file (\d+)$/gm)].reduce((s, m) => s + Number(m[1]), 0);
    const left = most - Number(read(d + "/memory.current")) + files;
    if (left < least) [least, capped] = [left, true];
  }
  return { free: least / 2 ** 30, capped };
}
