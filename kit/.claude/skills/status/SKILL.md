---
name: status
model: haiku
effort: low
description: "Workflow: one-screen summary of the board for the owner — what needs them first, then what is in UAT, in flight, blocked, stale, and recently done."
---

**Human output.** Read `docs/story-stick/plain-language.md` once per run.

Arguments: $ARGUMENTS — optional "since <date>" for recently done (default 7 days).

## Steps

1. Run `read-board`. Use only its data; say the time it was read.
   Also `bash .claude/scripts/run-loop.sh status`: whether the build/review loop is running and its
   last lines.
2. Write the summary in this order, skipping empty sections. One line per issue: **plain title (#n)**,
   then the one fact that matters.

```text
Board at <time> · Open release <version> (<REL status>): <in UAT>/<total> in UAT, latest <rc tag>
Loop: <running, on #n | not running (last: <its last line>)>

Needs you (<k>)
- **<title> (#n)**: question: <the question in one sentence> → <card link>
- **<title> (#n)**: in UAT since <rc tag>, test at <uat.url>
- Release <version> is ready to ship (every card In UAT): run ship-release

In progress (<k>)
- **<title> (#n)**: <building | in review>, <agent>, updated <when>

Blocked (<k>)
- **<title> (#n)**: waiting on #m <title>

Stale (<k>)
- **<title> (#n)**: no update for <days> days in <column>

Done since <date> (<k>)
- **<title> (#n)**

Up next
- <first 3 Ready issues in the open release, in the order build will take them>
- <count> stories already planned for later releases
```

3. End with one line: the single most useful thing the owner could do next.
