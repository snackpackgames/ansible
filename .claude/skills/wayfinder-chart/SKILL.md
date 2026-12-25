---
name: wayfinder-chart
description: Start a wayfinder effort with its destination type declared up front, so every later session knows what the map is producing (an implementation plan, an ADR, or a system doc).
argument-hint: "<the loose idea this effort is about>"
disable-model-invocation: true
---

<!-- Ported from snackpackgames/Rubbley .claude/skills/wayfinder-chart/SKILL.md (itself from snackpackgames/fiber). Adapted for Ansible; not kept in sync. -->

Chart a wayfinder map whose destination is **declared, not improvised**.

The `wayfinder` skill treats the destination as open-ended, so a charting session can shape its tickets for the wrong exit. This skill makes the destination a choice from a closed menu, taken before anything is charted.

## Procedure

1. **Read the menu.** Open `docs/agents/afk-pipeline.md` and read the *Destination types* table. It is the only definition; do not work from memory. Also read `documentation/wayfinder/maps-index.md`. If an open map already covers the idea, say so and ask whether to extend that map instead.

2. **Check for parked fog that's ready.** List open `wayfinder:parked` issues whose blockers are all closed:

   ```bash
   gh api "repos/snackpackgames/ansible/issues?state=open&labels=wayfinder:parked&per_page=100" --jq '.[].number' |
     while read -r n; do
       open=$(gh api "repos/snackpackgames/ansible/issues/$n/dependencies/blocked_by" --jq '[.[] | select(.state == "open")] | length')
       [ "$open" = 0 ] && gh api "repos/snackpackgames/ansible/issues/$n" --jq '"\(.html_url)\t\(.title)"'
     done
   ```

   Each result is a question an earlier map left behind, now askable. If one overlaps the idea being charted, offer to fold it in. If the user agrees, it becomes a ticket or *Not yet specified* line on the new map, and you close the parked issue with a comment linking the map. Mention ready ones that don't overlap in one line each and leave them alone. If there are none, say nothing.

3. **Have the user pick exactly one type.** Present all four with their terminal artifacts and ask. **Do not infer the type from the idea.** If the user is unsure, ask what they want to be holding when the effort is over: a feature built by the nightly agent, a feature they build themselves, a recorded decision, or a written system spec.

4. **Chart the map** in `snackpackgames/ansible`, following the *Chart the map* procedure of the `wayfinder` skill from the `mattpocock-skills` plugin. That skill sets `disable-model-invocation: true`, so you can't invoke it yourself. Read its file and follow it directly:

   ```bash
   ls -t ~/.claude/plugins/cache/*/mattpocock-skills/*/skills/engineering/wayfinder/SKILL.md | head -1
   ```

   If nothing is found, the plugin isn't installed: tell the user and stop. Never edit the plugin's copy; updates overwrite it.

5. **Narrow the destination grilling to scope.** The chosen type already fixes the *shape* of the destination, so do not reopen it. Grill only on how much of the idea this map covers and where the boundary falls. Everything past it goes in the map's *Out of scope* section.

6. **Write the type into the map verbatim**, in the format `docs/agents/afk-pipeline.md` specifies: a `**Type:**` line at the top of `## Destination`, above the prose. `/wayfinder-handoff` reads this line.

7. **Shape the tickets for the type.** For `afk-implementation` and `human-implementation`, each ticket resolves a decision a plan author would otherwise have to guess at. The map is done when a plan can be written with no further input. Title tickets like the existing ones: `[Grilling] ...`, `[Research] ...`, `[Prototype] ...`, `[Task] ...`.

   Add the type's terminal artifact to the map's `## Notes`, **followed by this disclaimer, which is not optional**:

   > Deliverables are produced only by `/wayfinder-handoff`. This line is orientation, not a *Plan, don't do* override — do not write the plan, the ADR, or the system doc from a `/wayfinder <map>` session.

   Without it, a mid-map session can read the artifact line as licence to write the deliverable while tickets are still open. **Name no skill that produces a deliverable in `## Notes`** for the same reason.

   Tickets leave their evidence where handoff can cite it:
   - **Research and grilling** resolutions too long for a comment go in `documentation/wayfinder/resolutions/<NNNN>-<slug>.md`, where `<NNNN>` is the zero-padded ticket number. The file reaches `master` through a docs PR, and the ticket gets a comment with the gist and a link. This replaces the plugin's never-merged research branch.
   - **Prototype** code stays on a pushed `prototype/<name>` branch. The ticket's resolution cites the branch and commit.

8. **Add the map to `documentation/wayfinder/maps-index.md`** through a docs PR on a sibling worktree, in the format the other maps use. Leave the merge to the maintainer.

9. **Stop.** Do not also resolve grilling, prototype or task tickets. Tell the user the map is charted, name the frontier tickets, and point them at:
   - `/wayfinder <map>` to work the tickets, one per session.
   - `/wayfinder-handoff <map>` once every ticket is closed and no decision is left open.

   Tell them too that unassigned frontier tickets labelled `wayfinder:grilling`, `wayfinder:research` or `wayfinder:prototype` are eligible for the nightly `wayfinding` automation. Assigning a ticket keeps it out of that queue.
