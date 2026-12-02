"""Rebuild a .rbxlx: take the ORIGINAL place file and replace every script's
Source with the file from the src tree (same path layout as rbxlx_extract.py).
Scripts that exist in src but not in the place are added as new ModuleScripts
(*.lua), Scripts (*.server.lua) or LocalScripts (*.client.lua) under the
matching parent instance. Nothing else in the place is touched.

usage: python3 rbxlx_pack.py original.rbxlx src_dir out.rbxlx
"""
import os, sys, xml.etree.ElementTree as ET
from xml.sax.saxutils import escape, quoteattr

src_file, src_dir, out_file = sys.argv[1], sys.argv[2], sys.argv[3]
root = ET.parse(src_file).getroot()
EXT = {"Script": ".server.lua", "LocalScript": ".client.lua", "ModuleScript": ".lua"}

def props(item): return item.find("Properties")
def name_of(item):
    for c in props(item):
        if c.get("name") == "Name": return c.text or ""
    return ""

seen = set()
by_path = {}
ref_counter = [100000]
def walk(item, path):
    nm = name_of(item)
    by_path[tuple(path + [nm])] = item
    cls = item.get("class")
    if cls in EXT:
        f = os.path.join(src_dir, *path, nm + EXT[cls])
        if os.path.exists(f):
            seen.add(os.path.normpath(f))
            for c in props(item):
                if c.get("name") == "Source":
                    c.text = open(f, encoding="utf-8").read()
        else:
            print("WARNING: no source file for", "/".join(path + [nm]))
    for k in item.findall("Item"): walk(k, path + [nm])
for it in root.findall("Item"): walk(it, [])

# new scripts
added = 0
for dirpath, _, files in os.walk(src_dir):
    for fn in sorted(files):
        full = os.path.normpath(os.path.join(dirpath, fn))
        if not fn.endswith(".lua") or full in seen: continue
        if fn.endswith(".server.lua"): cls, nm = "Script", fn[:-11]
        elif fn.endswith(".client.lua"): cls, nm = "LocalScript", fn[:-11]
        else: cls, nm = "ModuleScript", fn[:-4]
        rel = os.path.relpath(dirpath, src_dir).split(os.sep)
        parent = by_path.get(tuple(rel))
        if parent is None:
            sys.exit("ERROR: parent instance missing for new script " + full)
        ref_counter[0] += 1
        item = ET.SubElement(parent, "Item", {"class": cls, "referent": "NS" + str(ref_counter[0])})
        p = ET.SubElement(item, "Properties")
        n = ET.SubElement(p, "string", {"name": "Name"}); n.text = nm
        s = ET.SubElement(p, "string", {"name": "Source"}); s.text = open(full, encoding="utf-8").read()
        print("added new", cls, "/".join(rel + [nm])); added += 1

def ser(el, depth, out):
    ind = "  " * depth
    attrs = "".join(f" {k}={quoteattr(v)}" for k, v in el.attrib.items())
    kids = list(el)
    if kids:
        out.append(f"{ind}<{el.tag}{attrs}>\n")
        for k in kids: ser(k, depth + 1, out)
        out.append(f"{ind}</{el.tag}>\n")
    else:
        text = el.text or ""
        if el.get("name") == "Source":
            body = "<![CDATA[" + text.replace("]]>", "]]]]><![CDATA[>") + "]]>"
        else:
            body = escape(text)
        out.append(f"{ind}<{el.tag}{attrs}>{body}</{el.tag}>\n")
out = []
ser(root, 0, out)
open(out_file, "w", encoding="utf-8").write("".join(out))
print(f"wrote {out_file} ({len(seen)} scripts updated in place, {added} added)")
