---
name: wayfinder-handoff
description: Turn a finished wayfinder map into its terminal artifact (a committed implementation plan plus labelled issues, or an ADR or system doc) once every ticket is closed and no decision is left open.
argument-hint: "<map issue number or URL>"
disable-model-invocation: true
---

<!-- Ported from snackpackgames/Rubbley .claude/skills/wayfinder-handoff/SKILL.md (itself from snackpackgames/fiber). Adapted for Ansible; not kept in sync. -->

Hand a finished map off to whoever implements it: the nightly `implement` automation, a human, or nobody if the destination was a decision.

Read `docs/agents/afk-pipeline.md` first. It is the only definition of the destination types, preconditions, per-type procedures, Feel section and issue template. Follow it rather than the summary here, which only gives the order of operations.

## Preconditions

Each is a hard gate: on failure, report precisely what is missing and **stop**. Never emit a partial handoff, because an unattended agent will act on the issues.

1. **The map has a `**Type:**` line** (entry gate). Accept a number or a URL; maps live in `snackpackgames/ansible`. Look for the line under `## Destination`. If it is absent, **ask the maintainer which of the four types applies and patch the map** before continuing. Do not infer it from the title, prose or ticket mix.
2. **Every child ticket is closed** (entry gate). List the map's sub-issues and check each one's state. If any are open, name them and stop.
3. **No unresolved decision is about to be written into an issue** (standing gate, at every point in drafting, including after the plan has merged). If a question surfaces that the map never answered, **file it as a fresh child ticket on the map and stop**. Label it `wayfinder:research`, `wayfinder:prototype`, `wayfinder:grilling` or `wayfinder:task`; never create a literal `wayfinder:<type>` label. Missing design behaviour, feel, or a number with no source is a `wayfinder:grilling` ticket. Do not write the question into the issue as a "decide before merging" note.

## Dispatch on the declared type

**`afk-implementation` and `human-implementation`** differ only in the label applied at the end (`ready-for-agent` or `ready-for-human`):

1. Read every closed ticket's resolution, not just the map's one-line gists. Slice the work: one issue per roadmap slice, each sized to one `implement` run.
2. Write the plan to `documentation/plans/<NNNN>-<slug>.md`, following the existing plans' layout. A gameplay plan has a **Feel** section.
3. Commit on a `docs/<map-number>-<slug>` branch in a sibling worktree (never nested in the repo), open a PR with `Refs #<map>`, and **stop and ask the maintainer to merge it.** Never merge it yourself. Resume at step 4 once the merge is confirmed.
4. File the issues on the template, unlabelled and in roadmap order. Wire and check the `blocked_by` edges in a second pass, then apply the label last.
5. Index the handoff in the map's *Decisions so far* and in `documentation/wayfinder/maps-index.md`, and **leave the map open.**
6. **Park the fog**, then check *Closing a handed-off map*.

**`decision-record` and `system-spec`**: write the ADR or system doc, merge it the same way, and index it on the map. **Emit no issue and apply no label.** Then park the fog and close the map.

Never finish a handoff with a *Not yet specified* line that isn't a pointer to a parked issue.

## Resuming after the merge pause

Step 3 usually ends the session. A fresh `/wayfinder-handoff <map>` run must **detect work already done and continue, not repeat it**.

**Re-run preconditions 1 to 3 first, on every resume.** A precondition-3 stop deliberately leaves a fresh open ticket on the map, and a resume that skips the gates would carry that decision into an issue.

Then match the state, after `git fetch`:

- **Plan PR open, not merged**: say so and stop. Don't write a second plan.
- **Plan on `origin/master`, no issues filed**: resume at step 4.
- **Some or all issues filed** (check the map body and search for issues that reference the plan path): don't file duplicates. File any that are missing, verify the edges and labels, finish steps 5 and 6, and report what was already done.
- **Handoff already indexed on the map**: this is a post-handoff pass. Park any fog that isn't a pointer yet, then apply *Closing a handed-off map*: close the map if it passes, otherwise report which issues are still open.

## Tracker mechanics

Use `docs/agents/issue-tracker.md` for the `gh` calls. The REST sub-issue and dependency endpoints take an issue's **numeric database id**, not its number, and need `-F` so `gh` sends an integer.

In a Claude Code cloud session, the proxy refuses GraphQL, so most `gh issue` and `gh pr edit` commands fail. Use `gh api repos/snackpackgames/ansible/...` REST calls or the GitHub MCP tools instead.
