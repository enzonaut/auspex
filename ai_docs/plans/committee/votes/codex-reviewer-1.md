# Vote: codex-reviewer-1 (T-11, 2026-12-03)

## Decision 1: the self-heal spec

**Pick: B.** Scores: A 4, B 9, C 3.

Reasons:
- The spec obeys the brief: user tier fixes with undo and a notification, never sudo, system tier gets prepare plus notify, 4 triggers, no daemon, KDE exits early.
- The loop guard (cooldown, 2 attempts/24 h, daily cap 6, timeout, `AUSPEX_HEAL_RUN`) and the `heal/off` switch are sufficient. No lock-out risk is found.
- The fault is in the heal-agent permissions (section 9.2): Edit/Write on all of `~/repos/auspex/**` plus `auspex apply*` lets the agent run any code and widen its own permissions.
- The failed-fix path and the lock wait have 2 more defects. These are concrete and small, so B, not C.

Changes (at most 5):
1. Section 9.2: deny heal-agent Edit/Write on the repo paths `claude/**`, `hooks/**`, `bin/**`, `lib/**`, `agent/**`, `.claude/**` and `systemd/user/auspex-heal*`. Reason: apply runs the repo hooks (`auspex_run_hooks`) and deploys `claude/*.json`. Then the agent can run any code or widen its own settings. `claude/deny.json` protects only the deployed copies.
2. Section 9.2: replace `Bash(hyprctl -i *)` with `hyprctl -i * configerrors*`, `hyprctl -i * reload*` and `hyprctl instances*`. Reason: `dispatch exec`, `keyword` and `eval` give arbitrary exec and live config changes.
3. Section 11: on a failed fix, save the agent diff to `<run>/<fault>/agent.patch` and restore only the files that were clean before the attempt. Reason: if the run keeps the broken working-tree change, the operator's next `auspex apply` deploys it again.
4. Section 6.6: after `flock -w 60 -s` succeeds, release the apply lock at once. Do not hold it for the run. Reason: if the run holds the shared lock, the agent's own `auspex apply` (`flock -n`) and the operator's apply fail. This contradicts section 18.
5. `apply-drift`: a hand-edit or a changed hash is notify-only, with state `hand-edit`, and no agent until the hash changes again. Only a missing target goes to the agent. Reason: the agent must not overwrite the operator's hand-edits.

Minor item (not counted): a stale Hyprland instance or a failed socket call must count as "no Hyprland", not as a `hypr-config` fault.

## Decision 2: parked worktree T-8

**Pick: A.** Scores: A 8, B 7, C 2.

Reasons:
- The worktree has 0 commits ahead of its base and 2 unstaged docs edits: 1 table row in `SKILL.md` and +35/-3 in `reference/hyprland.md`.
- T-13 (PR #11, on main) covers the same text: the SDDM intro, `## herdr desktop`, the keys section and `## Tiling layout`. Main also adds `docs/checklists/herdr-desktop.md`, which T-8 does not have.
- Nothing in the draft is missing from main. The only difference is the wording of 1 heading ("Add a key" against "Keys list").
- Trash keeps a ref for 30 days, so a later recovery is possible. A patch file adds an untracked file with no value. C blocks the run close for no gain.
