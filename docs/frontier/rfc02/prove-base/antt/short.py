# Printed terms, shortened: names without their modules, choices and comparisons as they are written
import re, sys
def short(s):
    s = re.sub(r"(std|base|Prim|native)(\.[A-Za-z_]+)*\.", "", s); s = re.sub(r"^λ[^.]*\. ", "", s)
    s = re.sub(r"x'+|y'+", lambda m: m[0][0], s)
    # a choice, and a comparison of numbers, as they are written
    def close(s, i):
        d = 0
        for j in range(i, len(s)):
            if s[j] == "(": d += 1
            if s[j] == ")": d -= 1
            if d < 0: return j
        return len(s)
    cs = [(r" as \(λ x\. [^()]*\) \[ false ↦ λ x y\. y \| true ↦ λ x y\. x \]", "cond")]
    for name, t in (("eqb", "false true false"), ("ltb", "true false false"), ("leb", "true true false")):
        a, b, c = t.split(); cs.append((r" as \(λ x\. Bool\) \[ lt ↦ %s \| eq ↦ %s \| gt ↦ %s \]" % (a, b, c), name))
    cs.append((r" as \(λ x\. Bool\) \[ false ↦ true \| true ↦ false \]", "not"))
    for _ in range(400):
        hit = None
        for r, name in cs:
            m = re.search(r, s)
            if m: hit = (m, name); break
        if not hit: break
        m, name = hit; d = 0; k = m.start() - 1
        while k >= 0:                       # back to the `elim` that this belongs to
            if s[k] == ")": d += 1
            if s[k] == "(":
                if d == 0: break
                d -= 1
            k -= 1
        head = s[k + 1:m.start()]; head = head[5:] if head.startswith("elim ") else head
        if name in ("eqb", "ltb", "leb"): head = re.sub(r"^\(compare (.*)\)$", r"\1", head, flags=re.S)
        s = s[:k + 1] + name + " " + head + s[m.end():]
    s = s.replace("18446744073709551616", "2^64").replace("9223372036854775808", "2^63")
    s = re.sub(r"\(cond ((?:[^()]|\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))*)\) ", r"cond \1 ", s)
    return s
if __name__ == "__main__": print(short(sys.stdin.read()), end="")
