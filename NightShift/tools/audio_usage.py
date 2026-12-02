"""Table: every AudioConfig sound key -> where it is actually played in code."""
import os, re, sys
src = sys.argv[1]
cfg = open(os.path.join(src, "ReplicatedStorage/Shared/Config/AudioConfig.lua")).read()
body = cfg[cfg.index("AudioConfig.Sounds"):]
keys = re.findall(r'^\t([A-Za-z0-9_]+) = \{ id = ([^,]+),', body, re.M)
files = []
for dp, _, fs in os.walk(src):
    for f in fs:
        if f.endswith(".lua") and "AudioConfig" not in f and "AudioAssetManifest" not in f:
            files.append(os.path.join(dp, f))
texts = {f: open(f).read() for f in files}
print("| key | source | called from |")
print("|---|---|---|")
for k, ident in keys:
    hits = sorted({os.path.basename(f).split(".")[0] for f, t in texts.items() if re.search(r'["\']' + re.escape(k) + r'["\']|\.' + re.escape(k) + r'\b', t)})
    if not hits and re.search(r'layers = \{[^}]*"' + re.escape(k) + '"', cfg):
        hits = ["(layer of another sound)"]
    src_kind = "built-in" if "BUILTIN" in ident else ("custom id" if "rbxassetid" in ident else ident.strip())
    print(f"| {k} | {src_kind} | {', '.join(hits) if hits else '**NOT CALLED**'} |")
