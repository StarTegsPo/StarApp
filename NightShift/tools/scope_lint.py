"""Heuristic: top-level `local function X` / `local X` used on an EARLIER line
(inside a function body) -> that earlier code sees a global, not the local."""
import os, re, sys
decl = re.compile(r'^local (?:function )?([A-Za-z_][A-Za-z0-9_]*)')
for dp, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        if not f.endswith(".lua"): continue
        p = os.path.join(dp, f); lines = open(p).read().split("\n")
        code = [re.sub(r'--.*$', '', re.sub(r'"[^"]*"|\'[^\']*\'', '""', l)) for l in lines]
        declared = {}
        for i, l in enumerate(lines):
            m = decl.match(l)
            if m and m.group(1) not in declared: declared[m.group(1)] = i
        for name, at in declared.items():
            pat = re.compile(r'(?<![\w.:])' + re.escape(name) + r'(?!\w)')
            for j in range(at):
                if pat.search(code[j]) and not code[j].lstrip().startswith("local " + name) and not re.match(r'^\s*local\s+' + re.escape(name) + r'\b', code[j]):
                    print(f"{p}:{j+1}: '{name}' used before its local declaration on line {at+1}: {lines[j].strip()[:100]}")
