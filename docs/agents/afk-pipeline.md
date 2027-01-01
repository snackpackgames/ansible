<!-- Ported from snackpackgames/Rubbley docs/agents/afk-pipeline.md (itself from snackpackgames/fiber). Adapted for Ansible; not kept in sync. -->

# AFK Implementation Pipeline

How a finished wayfinder map becomes something to build: plans on `master` and labelled issues, or an ADR or system doc. This page is the only definition of destination types, handoff preconditions, the Feel section, the issue template and fog parking. `/wayfinder-chart` and `/wayfinder-handoff` follow it.

```
/wayfinder-chart <idea>              session 1
    pick a destination type, chart the map

/wayfinder <map>                     sessions 2..n
    resolve one ticket per session

/wayfinder-handoff <map>             final session
    plan(s) → merged to master → labelled issue(s) → fog parked
```

Maps, tickets, resolutions, plans and emitted issues all live in `snackpackgames/ansible`.

## Destination types

Every map declares exactly one. This table is the only definition; skills reference it rather than restating it.

| Type | Terminal artifact |
|---|---|
| `afk-implementation` | plan(s) in `documentation/plans/` + `ready-for-agent` issue(s) |
| `human-implementation` | plan(s) in `documentation/plans/` + `ready-for-human` issue(s) |
| `decision-record` | ADR in `documentation/adr/` |
| `system-spec` | doc in `documentation/systems/<system>.md` |

Destination types are separate from the tracker's labels. A type maps onto one of the canonical labels in [`triage-labels.md`](triage-labels.md); it never introduces a new one. A map's `## Notes` may add supporting artifacts, such as an ADR or `GLOSSARY.md` terms alongside a plan. They ship in the plan's PR.

The type is recorded in the map body as a machine-readable line:

```markdown
## Destination

**Type:** `afk-implementation`

The roguelike expedition loop is specified and ready to implement: ...
```

If a map has no type line, handoff asks the maintainer which type applies and patches the map. It never infers the type, even when the prose mentions one.

## Sources of design truth

Ansible has no separate design document. A plan's design answers come from, in order:

1. The map's closed tickets and the resolution files they link in `documentation/wayfinder/resolutions/`.
2. ADRs in `documentation/adr/`, and `GLOSSARY.md` for terms.
3. Validated prototypes, cited as `<branch>` @ `<commit>`. The branch must be pushed.

`documentation/references/legacy-gdds.md` is background, not a decision. If a source contradicts a later resolution, the later one wins and the plan says so.

The implementing agent starts cold from `master`. A resolution file that exists only on an unmerged branch must be merged before or with the plan that cites it. A decision recorded only in a ticket comment must be written into the plan in full, with a link.

## Gameplay plans

A plan is a **gameplay plan** if it changes something a player would notice as feel or balance:

- balance or pacing numbers in `sim-core/` (stats, AP costs, recovery, reward and damage values, Success Chance, Jump Budget);
- battle camera, playback speed, hit-stop, animation or audio timing;
- touch targeting, input or HUD layout;
- shaders, VFX or character visuals.

A gameplay plan cites the resolution(s) it implements and has a **Feel** section answering:

1. **Reference**: the prototype it matches (`<branch>` @ `<commit>`), or an explicit "no prototype reference".
2. **Numbers**: each value, its source ticket, and the file that will hold it. Game rules belong in `sim-core/`, presentation values in `client/`.
3. **Guard**: the Rust, Go or GUT tests that pin the values.
4. **Playtest**: what the maintainer tries to approve it, live or from `scripts/record_playtest.sh` footage. See [the playtesting guide](../../documentation/playtesting.md).

A missing prototype reference is **not** a stop: the section says so, and the playtest covers it. A number with no source **is** a stop under precondition 3. Other plans have no Feel section.

## Handoff preconditions

Hard gates. On any failure, report what is missing and stop without emitting anything.

Preconditions 1 and 2 are **entry gates**, checked before anything is written. Precondition 3 is a **standing gate**: it applies at every point in drafting, including after the plan has merged. Re-run all three on every resumed handoff.

1. The map carries a `**Type:**` line. If absent, ask and patch the map first.
2. Every child ticket is closed. An open ticket means the way is not clear yet.
3. No unresolved decision is about to be written into an emitted issue. That includes what the design asks for, how it should feel, and any number with no source. If drafting surfaces a question the map never answered, file it as a fresh child ticket on the map, labelled `wayfinder:research`, `wayfinder:prototype`, `wayfinder:grilling` or `wayfinder:task`, and stop. Design answers come from the maintainer, never from the plan's author.

An agent-ready issue must be answerable without a human. PR triage enforces this too: rule `H11` sends a PR to human review if its issue has a heading such as `Decide before merging`, `Open questions` or `Unresolved` (see [`pr-triage.md`](pr-triage.md)).

## Handoff: `afk-implementation` and `human-implementation`

Identical procedures; they differ only in the label applied at the end.

1. **Slice.** One plan per map, unless the map covers features that can ship independently. One issue per slice of its roadmap, each sized to a single nightly `implement` run:
   - The run is killed after 50 minutes and is told to stop if it isn't ready to test after 35 (limits live in `.agent-factory/automations/implement.yaml`).
   - Aim to stay inside triage rule `H5`: at most 25 files and 800 changed lines.
   - Put scene, binary asset and tooling changes in their own slices where practical. Rules `H1` and `H4` send those PRs to human review.
2. **Write** the plan to `documentation/plans/<NNNN>-<slug>.md`, where `<NNNN>` is one above the highest number there. Follow the existing plans:
   - a header with the originating map, destination type, handoff date, and source resolutions and prototypes;
   - **1. Architecture Summary**;
   - **2. Testing Seams**;
   - **3. Implementation Roadmap**: the slices in dependency order, each with its scope, files, tests and blockers;
   - **4. Explicitly Out of Scope**.

   A gameplay plan adds a [Feel section](#gameplay-plans) after Testing Seams. Use `GLOSSARY.md` terms throughout.
3. **Merge the plan to `master` before filing any issue.** Commit on a `docs/<map-number>-<slug>` branch in a sibling worktree. In the same PR, update the map's heading in [`maps-index.md`](../../documentation/wayfinder/maps-index.md) to **Handed Off** with a link to the plan. Open the PR with `Refs #<map>`, never `Closes`, then stop and ask the maintainer to merge. Triage will label it `merge:high-risk`, which is expected: a plan needs a closing link to a `ready-for-agent` issue, and this one has none. Resume at step 4 once the merge is confirmed.

   The order matters. The `implement` run branches from `master`, so an issue that points at an unmerged plan sends it to a file that doesn't exist.
4. **File the issues** in roadmap order, because the `implement` run picks the oldest eligible one. Use this template. The automation looks for the `What to build` heading by name:

   ```markdown
   ## Parent

   [<map title>](<map link>)

   ## What to build

   <what this delivers, and the map decisions that narrowed it, each linked>

   Follow **`documentation/plans/<file>.md`**, <which roadmap slice this covers>.

   - <concrete item>

   ## Testing Seam

   <where it is tested (Rust, Go bridge or GUT), what the tests prove, and the
    scoped command to run while working, e.g. `bash scripts/test.sh --rust-only`>

   ## Acceptance criteria

   - [ ] <behaviour, one per line>
   - [ ] Values from the plan's Feel section live in the files it names and are pinned by tests; the PR body copies its playtest steps for the maintainer   <!-- gameplay plans only -->
   - [ ] Every new `client/` script is committed with its `.gd.uid`   <!-- client work only -->
   - [ ] `bash scripts/test.sh` passes
   - [ ] PR body has `Closes #<n>`

   ## Out of scope

   <what belongs to sibling issues, or was ruled out on the map>
   ```

   File them **without** the ready label. Once every issue has a number, wire native `blocked_by` edges in a second pass (see [`issue-tracker.md`](issue-tracker.md#conventions)) and check them. Apply the label last: `ready-for-agent` for `afk-implementation`, `ready-for-human` for `human-implementation`. A labelled issue with a missing edge can be picked up that night in the wrong order.
5. **Index the handoff** in the map's *Decisions so far*, linking the merged plan and every emitted issue. Add the issue links under the map in `maps-index.md` through a small docs PR. **Leave the map open**: it closes when the emitted issues have closed, not when they are filed.
6. **Park the fog**: see [Parking the fog](#parking-the-fog). Then check the [closing rule](#closing-a-handed-off-map).

## Handoff: `decision-record` and `system-spec`

Write the ADR (next free number in `documentation/adr/`) or system doc, merge it as in step 3 above, and index it on the map. **No issue is emitted and no label is applied**, because there is nothing for an agent to implement. Then [park the fog](#parking-the-fog) and [close the map](#closing-a-handed-off-map).

## Parking the fog

A handed-off map can still have items under *Not yet specified*: questions in scope that can't be ticketed until something else exists. Left there, nothing ever brings them back up. Parking moves each one onto the thing it's waiting for.

For each item under *Not yet specified* (a "none" placeholder counts as empty):

1. **Name its trigger**: the issue whose closing makes the question sharp enough to ask. Prefer the issue for the missing system itself; failing that, the map that owns that area. If neither exists, file a short `needs-triage` issue naming the missing system and use that. Never park against nothing.
2. **File a parked issue**, labelled `wayfinder:parked`, on this template:

   ```markdown
   ## Suspected question

   <the fog item, as loosely or as fully as the map had it>

   ## Parked from

   <link to the map>. It was in scope there but couldn't be ticketed yet.

   ## Waiting on

   <link to the trigger issue>: <what about it makes this askable>

   ## When the trigger closes

   Chart this as a new map, or as a ticket on an open map that covers the area. Close this issue when you do, linking where it went.
   ```

   If the label doesn't exist yet, create it once:

   ```bash
   gh label create "wayfinder:parked" -R snackpackgames/ansible --color "C5DEF5" --description "Fog from a handed-off map, waiting on its trigger issue"
   ```

   A parked issue is **not** a sub-issue of the map: an open child would fail precondition 2 on every later resume. Never give it a `ready-for-*` label or another `wayfinder:` type, since those put it in a nightly automation's queue.
3. **Wire `blocked_by`** from the parked issue to its trigger.
4. **Rewrite the item on the map** as a one-line pointer under *Not yet specified*: `- [<parked issue title>](link), waiting on [<trigger title>](link)`.

Parking is done when every *Not yet specified* line is such a pointer. An item that turns out to be past the destination is ruled out of scope instead.

## Closing a handed-off map

Close the map as completed when both hold:

- every issue the handoff emitted is closed, and
- the fog is fully parked.

Any session that runs `/wayfinder-handoff` on an already-handed-off map checks this rule and closes the map if it passes. Maps handed off before this page existed were closed at handoff; leave those closed.

## Why readiness is dependency edges

The whole `ready-for-agent` chain is labelled at once. Readiness is expressed as GitHub's native `blocked_by` edges, and `scripts/check_factory_queue.py` queries those rather than reading prose. An issue is eligible when it is open, labelled, unassigned, has no open blocker, and no open PR already targets it. To check one by hand:

```bash
gh api repos/snackpackgames/ansible/issues/<n>/dependencies/blocked_by \
  --jq '[.[] | select(.state == "open")] | length'
```

`0` means no open blockers. An issue with no dependencies returns `[]`, which also counts as `0`.
