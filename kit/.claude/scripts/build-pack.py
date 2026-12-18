#!/usr/bin/env python3
"""build-pack.py - one context pack per card for the project's build loop.

Usage: python3 build-pack.py <spec path> [--measure]
  <spec path>  the card's requirement file, e.g. docs/requirements/EP-Example/CR-08_Width-limit.md
  --measure    print bytes: today's read set vs this pack (nothing else)

Writes the pack to stdout. The loop would write it to .uat/pack-<card>.md and tell the session to read
it first. The pack holds, in full and unchanged: the story, the story a CR changes, every decision row
and golden case the story cites by ID (from any epic), and the design-doc lines it cites. Everything
else is listed by ID and title only, so the agent can still open it when the story needs it.
Run from the repo root.
"""
import json, re, sys
from pathlib import Path

REQ = Path("docs/requirements")
ID = re.compile(r"\b(?:(EP-[A-Za-z-]+)/)?((?:[A-Z]{2})-(?:D\d+|GC-\d+))\b")
KEYS = {}  # epic key (TW) -> epic folder, read from README's "Epic keys" line
for k, name in re.findall(r"`([A-Z]{2})` = ([A-Za-z-]+)", (REQ / "README.md").read_text(encoding="utf-8")):
    KEYS[k] = REQ / f"EP-{name}"

RULES_CARD = """## Rules for this session (the full text is in docs/requirements/README.md "Agent rules" and docs/story-stick/rules.md; open them only if a rule here is unclear)
- Build only what this story says; anything else is a follow-up (rules.md, Follow-ups).
- Never change requirement text, golden-case expected values or decisions; only `## Implementation notes` (defects: `## Fix notes`). If one looks wrong or a choice is the owner's: record-decision and stop.
- Stack rules (layers, where logic lives): REVIEW.md.
- Each AC gets a test named after it (ST02_AC3_...); golden cases are loaded from golden-cases.json by ID, never copied.
- Front end: phone first (375x812 touch, then 1280x800), Playwright at both sizes, screenshots of every screen touched; 44px targets, no hover-only controls.
- Run checks with .claude/scripts/checks.sh (it prints a short summary; full logs stay in .uat/checks/). Read only what you need from a log.
- Batch your reads: open every file you already know you need in one turn.
"""


def text(p):
    return Path(p).read_text(encoding="utf-8")


def decision_rows(folder):
    """{id: full table row} for every | XX-Dn | row in the epic's decisions.md"""
    f = folder / "decisions.md"
    rows = {}
    if f.exists():
        for line in text(f).splitlines():
            m = re.match(r"\|\s*([A-Z]{2}-D\d+)\s*\|", line)
            if m:
                rows[m.group(1)] = line
    return rows


def golden(folder):
    f = folder / "golden-cases.json"
    if not f.exists():
        return {}
    data = json.loads(text(f))
    cases = data.get("cases", data) if isinstance(data, dict) else data
    return {c.get("id"): c for c in cases if isinstance(c, dict)}


def title(row):
    m = re.search(r"\*\*(.+?)\*\*", row)
    return (m.group(1) if m else row.split("|")[2].strip())[:90]


def cited(spec_text):
    out = set()
    for epic, i in ID.findall(spec_text):
        out.add(i)
    return out


def changed_story(spec):
    m = re.search(r"\(→\s*(ST-\d+|CR-\d+)", text(spec))
    if not m:
        return None
    hits = sorted(spec.parent.glob(f"{m.group(1)}_*.md"))
    return hits[0] if hits else None


def build(spec):
    spec = Path(spec)
    folder = spec.parent if spec.parent.name.startswith("EP-") else None
    st = text(spec)
    parts = [f"# Context pack for {spec}\n", RULES_CARD]
    parts.append(f"## The story (full)\n\n{st}")
    cs = changed_story(spec)
    if cs:
        st += text(cs)
        parts.append(f"## The story this CR changes: {cs.name} (full)\n\n{text(cs)}")
    ids = cited(st)
    # decisions cited by ID, from whichever epic owns the key
    for key in sorted({i[:2] for i in ids}):
        ep = KEYS.get(key)
        if not ep:
            continue
        rows, cases = decision_rows(ep), golden(ep)
        d_hit = [rows[i] for i in sorted(ids) if i in rows]
        g_hit = [cases[i] for i in sorted(ids) if i in cases]
        if d_hit:
            head = text(ep / "decisions.md").splitlines()
            hdr = next((l for l in head if l.startswith("| ID") or l.startswith("| #")), "")
            parts.append(f"## Decisions cited from {ep.name}/decisions.md (rows unchanged)\n\n{hdr}\n|---|---|---|---|\n" + "\n".join(d_hit))
            others = [f"{i}: {title(r)}" for i, r in rows.items() if i not in ids]
            if others:
                parts.append(f"Other {ep.name} decisions (open decisions.md if the story needs one):\n" + "\n".join(f"- {o}" for o in others))
        if g_hit:
            parts.append(f"## Golden cases cited from {ep.name}/golden-cases.json (tests load them from the file by ID)\n\n```json\n" + "\n".join(json.dumps(c, separators=(",", ":")) for c in g_hit) + "\n```")
    if folder:
        epic = text(folder / "epic.md")
        cut = re.split(r"\n## (Stories|Story list|Release|Gate)", epic)[0]  # goals/non-goals, not the story table
        parts.append(f"## Epic summary ({folder.name}/epic.md, up to its story list)\n\n{cut}")
    return "\n\n".join(parts)


def todays_read_set(spec):
    spec = Path(spec)
    files = ["docs/requirements/README.md", "docs/story-stick/rules.md",
             "docs/story-stick/plain-language.md", ".claude/skills/build/SKILL.md",
             ".claude/skills/run-checks/SKILL.md", ".claude/skills/open-pr/SKILL.md", spec]
    if spec.parent.name.startswith("EP-"):
        for n in ("epic.md", "decisions.md", "golden-cases.json"):
            if (spec.parent / n).exists():
                files.append(spec.parent / n)
    cs = changed_story(spec)
    if cs:
        files.append(cs)
    return sum(len(Path(f).read_bytes()) for f in files)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")  # Windows defaults to cp1252, which has no ⅞ or →
    pack = build(sys.argv[1])
    if "--measure" in sys.argv:
        print(f"{todays_read_set(sys.argv[1])} {len(pack.encode())} {sys.argv[1]}")
    else:
        print(pack)
