#!/usr/bin/env python3
"""Keeps the Swift code, the interaction map and the domain map in step.

  python3 scripts/maps.py --check   what GitHub runs: fails and says what doesn't match
  python3 scripts/maps.py --write   rebuilds spec/code-map.md from the code

Checks:
  1. Every Swift file starts with a Map block (what it does, domain objects, interactions).
  2. Every interaction in spec/interaction-map.md is marked on at least one function, with the same title,
     and every mark in the code is on the map.
  3. Every box in spec/domain-map.md is a type in the code, and every domain object a file names is a box.
  4. Every type, and every function other files can call, has a description.
  5. spec/code-map.md is up to date.
"""
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDERS = ["AvalonKit/Sources/*/*.swift", "App/*.swift", "Shared/*.swift", "TV/*.swift", "Watch/*.swift", "Widgets/*.swift"]
DECL = re.compile(r"^(\s*)((?:(?:public|private|fileprivate|internal|static|final|indirect|mutating|override|@[A-Za-z]+(?:\([^)]*\))?)\s+)*)"
                  r"(struct|class|enum|protocol|extension|func)\s+([A-Za-z_][A-Za-z0-9_.]*)")
MARK = re.compile(r"^\s*/// Interaction (I-\d\d): (.+?)\.?$")
# Names Apple's frameworks (or a protocol described once) require; describing each one adds nothing.
FRAMEWORK = {"body", "path", "makeCoordinator", "makeUIViewController", "updateUIViewController", "contactViewController",
             "locationManager", "placeholder", "getSnapshot", "getTimeline", "evaluate"}


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def swift_files():
    found = []
    for pattern in FOLDERS:
        found += [os.path.relpath(p, ROOT) for p in sorted(glob.glob(os.path.join(ROOT, pattern)))]
    return found


def scan(path):
    """The Map block, the declarations and the interaction marks of one file."""
    lines = read(path).split("\n")
    info = {"path": path, "does": "", "domain": [], "interactions": [], "types": [], "marks": [], "bare": [], "block": False}
    if lines[0].startswith("// Map"):
        info["block"] = True
        for line in lines[1:]:
            if not line.startswith("//"):
                break
            key, _, value = line[2:].strip().partition(":")
            names = [v.strip() for v in value.split(",") if v.strip() not in ("", "none")]
            if key == "Does":
                info["does"] = value.strip()
            elif key == "Domain":
                info["domain"] = names
            elif key == "Interactions":
                info["interactions"] = names
    in_text = False
    pending = []
    for i, line in enumerate(lines):
        if line.count('"""') % 2:
            in_text = not in_text
        if in_text:
            continue
        mark = MARK.match(line)
        if mark:
            pending.append(mark.groups())
        m = DECL.match(line)
        if not m:
            continue
        _, words, kind, name = m.groups()
        for number, title in pending:
            info["marks"].append((number, title, name))
        pending = []
        if kind == "extension":
            continue
        if kind != "func":
            info["types"].append(name)
        above = i - 1
        while above >= 0 and lines[above].strip().startswith("@"):
            above -= 1
        described = above >= 0 and lines[above].strip().startswith("//")
        if not described and not (kind == "func" and ("private" in words or name in FRAMEWORK)):
            info["bare"].append(f"{path}:{i + 1} {kind} {name}")
    return info


def interactions():
    rows = re.findall(r"^\| (I-\d\d) \| ([^|]+?) \| ([^|]+?) \|", read("spec/interaction-map.md"), re.M)
    return {number: (title, who) for number, title, who in rows}


def drawn_interactions():
    diagram = read("spec/interaction-map.md").split("```mermaid")[1].split("```")[0]
    return set(re.findall(r"I-\d\d", diagram))


def domain_boxes():
    return set(re.findall(r"^class ([A-Za-z0-9]+):::", read("spec/domain-map.md"), re.M))


def build(files, table, boxes):
    out = ["# Code map", "",
           "Which code does what. **Made by `scripts/maps.py` from the code itself; don't edit it by hand.** "
           "Read it with the [interaction map](interaction-map.md) and the [domain map](domain-map.md).", "",
           "## From an interaction to the code", "", "| # | Interaction | Function | File |", "|---|---|---|---|"]
    for number, (title, _) in sorted(table.items()):
        for f in files:
            for n, _, name in f["marks"]:
                if n == number:
                    out.append(f"| {number} | {title} | `{name}` | [{f['path']}](../{f['path'].replace(' ', '%20')}) |")
    out += ["", "## From a domain object to the code", "", "| Object | Declared in | Also used in |", "|---|---|---|"]
    for box in sorted(boxes, key=str.lower):
        home = [f["path"] for f in files if box in f["types"]]
        used = [os.path.basename(f["path"]) for f in files if box in f["domain"] and f["path"] not in home]
        out.append(f"| `{box}` | {', '.join(f'[{h}](../{h})' for h in home)} | {', '.join(used) or '-'} |")
    out += ["", "## From a file to the maps", ""]
    folder = None
    for f in files:
        here = os.path.dirname(f["path"])
        if here != folder:
            folder = here
            out += ["" if out[-1] else None, f"### {folder}", "", "| File | What it does | Interactions |", "|---|---|---|"]
            out = [x for x in out if x is not None]
        out.append(f"| [{os.path.basename(f['path'])}](../{f['path']}) | {f['does']} | {', '.join(f['interactions']) or '-'} |")
    text = "\n".join(out) + "\n"
    return re.sub(r"\n{3,}", "\n\n", text)


def main():
    files = [scan(p) for p in swift_files()]
    table, drawn, boxes = interactions(), drawn_interactions(), domain_boxes()
    problems = []
    for f in files:
        if not f["block"] or not f["does"]:
            problems.append(f"{f['path']}: no Map block at the top")
        problems += [f"{f['path']}: '{d}' isn't a box in the domain map" for d in f["domain"] if d not in boxes]
        problems += [f"{f['path']}: {n} isn't in the interaction map" for n in f["interactions"] if n not in table]
        for number, title, name in f["marks"]:
            if number not in table:
                problems.append(f"{f['path']}: {name} is marked {number}, which isn't in the interaction map")
            elif table[number][0] != title:
                problems.append(f"{f['path']}: {name} calls {number} '{title}'; the map says '{table[number][0]}'")
            if number not in f["interactions"]:
                problems.append(f"{f['path']}: {name} is marked {number}, but the Map block doesn't list it")
        problems += [f"{b}: no description" for b in f["bare"]]
    marked = {n for f in files for n, _, _ in f["marks"]}
    problems += [f"{n} ({table[n][0]}) isn't marked on any function" for n in sorted(set(table) - marked)]
    problems += [f"{n} is in the table but not in the drawing" for n in sorted(set(table) - drawn)]
    problems += [f"{n} is in the drawing but not in the table" for n in sorted(drawn - set(table))]
    declared = {t for f in files for t in f["types"]}
    problems += [f"domain map: no Swift type named {b}" for b in sorted(boxes - declared)]
    used = {d for f in files for d in f["domain"]}
    problems += [f"domain map: no file's Map block names {b}" for b in sorted(boxes - used)]

    target = os.path.join(ROOT, "spec/code-map.md")
    text = build(files, table, boxes)
    if "--write" in sys.argv:
        with open(target, "w", encoding="utf-8") as out:
            out.write(text)
    elif not os.path.exists(target) or read("spec/code-map.md") != text:
        problems.append("spec/code-map.md is out of date: run python3 scripts/maps.py --write")

    if problems:
        print(f"{len(problems)} things don't match:\n" + "\n".join(problems))
        return 1
    print(f"In step: {len(files)} files, {len(table)} interactions, {len(boxes)} domain objects.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
