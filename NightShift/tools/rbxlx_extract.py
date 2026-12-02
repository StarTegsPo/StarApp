"""Extract scripts from a .rbxlx into a directory tree and print an instance tree summary."""
import sys, os, xml.etree.ElementTree as ET
src, out = sys.argv[1], sys.argv[2]
tree = ET.parse(src); root = tree.getroot()
EXT = {"Script": ".server.lua", "LocalScript": ".client.lua", "ModuleScript": ".lua"}
counts = {}
lines = []
def name_of(item):
    p = item.find("Properties")
    for c in p:
        if c.get("name") == "Name": return c.text or ""
    return "?"
def walk(item, path, depth):
    cls = item.get("class"); nm = name_of(item)
    counts[cls] = counts.get(cls, 0) + 1
    kids = [k for k in item if k.tag == "Item"]
    if cls in EXT or depth < 4 or cls in ("Folder","Model","ScreenGui"):
        if depth < 7: lines.append("  "*depth + f"{cls} {nm} ({len(kids)})")
    if cls in EXT:
        srcp = [c for c in item.find("Properties") if c.get("name") == "Source"]
        d = os.path.join(out, *path); os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, nm + EXT[cls]), "w") as f: f.write(srcp[0].text or "" if srcp else "")
    for k in kids: walk(k, path + [nm], depth + 1)
for it in root:
    if it.tag == "Item": walk(it, [], 0)
open(os.path.join(out, "_tree.txt"), "w").write("\n".join(lines))
print(sorted(counts.items(), key=lambda x: -x[1])[:40])
