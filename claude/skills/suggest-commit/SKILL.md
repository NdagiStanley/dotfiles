---
name: suggest-commit
description: Suggest a czg commit (type, message, description) for the staged changes, formatted for copy-pasting into czg prompts. Use when the user asks for a suggested commit, commit message, or "the commit in the format type/message/description".
---

# Suggest a czg commit

Write a commit suggestion that the user can paste into the `czg` prompts one field at a time. Do not run the commit; only suggest it.

## Steps

1. Run `git diff --cached --stat` and `git status --short` in the repo being committed. If the session has worked in several repos, use the one the work happened in.
   - Base the suggestion on **staged** changes only. Check `git log -3 --stat` too, in case some of the work is already committed.
   - If nothing is staged, say so and suggest a commit for the unstaged changes, labelled as such.
   - If related changes are still unstaged, give a second suggestion for when they are staged too, and say in one line what's missing from the staged set.
   - Point out untracked files that look unrelated (e.g. notes or exports) and should stay out of the commit.
2. Read `~/.czrc` to check the allowed types and `maxHeaderLength` (currently 50).
3. Write the fields:
   - **type**: one value from `~/.czrc` (e.g. `docs`, `feat`, `fix`, `chore`).
   - **message**: imperative, lowercase start, no trailing period, no emoji. It must be **≤ maxHeaderLength characters including the `type: ` prefix** (so with `docs: `, at most 44 characters for the message).
   - **description**: one line, with `|` between body lines (czg's line-break character). Each part says what changed and where. No `Co-Authored-By` trailer.

## Output format

Each field gets a plain label on its own line, then **only the value** in its own code block. Don't put the `type:` / `message:` / `description:` labels inside the code blocks:

type:
```
docs
```
message:
```
add CSV copy of UAE HS code list
```
description:
```
Add hs-codes.csv converted from hs-codes.json|Note the file in AGENTS.md
```

When there's a second option (staged plus unstaged), add a one-line heading before each set saying which files it covers.
