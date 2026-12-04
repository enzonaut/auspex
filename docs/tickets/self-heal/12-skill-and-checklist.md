# 12 Skill text and live-test checklist

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-sketch`
**Kind:** docs
**Review:** light
**Check:** `bin/auspex check skill`
**Own:** `agent/skills/auspex/SKILL.md` (1 new section only), `docs/checklists/self-heal.md`
**Do not touch:** `agent/skills/auspex/reference/`, `lib/`, `bin/`, `hooks/`, `systemd/`, `manifest/`, `claude/`, `config/`, `system/`, `themes/`, `tests/`, `docs/specs/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

The auspex skill tells the interactive agent how self-heal works, how to read its reports and how to turn it off. `docs/checklists/self-heal.md` lists the live tests L1 to L6 for the operator, with a place to record Open question 1.

Requirement: none of its own. The checklist is the live proof of R2 to R16 that the bats tests cannot give.

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 12, 13, 14, 17.2 and Open questions 1, 8 and 10. If the spec is missing, send BLOCKED.
- Skill: add 1 section `## Self-heal` to `agent/skills/auspex/SKILL.md`, after `## Undo` and before `## Checks`. Keep it short, in Simplified Technical English:
  - What starts a heal run (apply, undo, Hyprland reload, a failed unit, the 30 min timer).
  - It changes only the user tier and commits as `heal <fault id>`. A system step gets `auspex system prepare` and a notification.
  - `auspex heal status` and `auspex heal log` show what it did. Read them before you change a file that heal changed.
  - `auspex heal off --reason <text>` and `auspex heal on`. Off before a long hand-edit session.
  - Do not edit `~/.local/state/auspex/heal/` by hand.
  - Change no other section. The skill tree deploys through the manifest, so do not run `auspex apply`.
- Checklist: copy the form of `docs/checklists/herdr-desktop.md`: the "only observes" line, who runs it, the spec line, the Result column rule, and numbered tables. Items (17.2):
  - L1: after `auspex apply`, `systemctl --user list-timers auspex-heal.timer` shows the timer, and `auspex heal status` shows "on".
  - L2: put a syntax error in `config/hypr/equator.lua`, commit, `auspex apply`, wait. The agent fixes it and commits `heal <id>`, applies, the error banner goes away, 1 notification shows, and `auspex heal log` shows the fault. Then `auspex undo` and `git revert` the test commits. Record Open question 1: did `config.reloaded` fire on the error config (yes or no, and what kicked the run).
  - L3: from a herdr pane, rename `~/.config/hypr/equator.lua` away and back. The reload remedy fixes it with no agent call (`auspex heal log`).
  - L4: run `systemctl --user kill --signal=KILL herdr-desktop.service` 6 times in 60 s. `auspex-heal-kick@herdr-desktop.service.service` runs, and the restart remedy brings the app back.
  - L5: in KDE Plasma, no heal notification shows, `heal.log` has 1 "not Hyprland" line, and `auspex check kde-untouched` passes.
  - L6: `auspex heal off --reason test`, repeat the L2 error: no run starts. Then `auspex heal on` and fix the error by hand.
- Add a WARNING line before L2 and L4: they break the desktop on purpose; run them in a herdr pane that stays open, and note the generation number first.
- Add a "Records" table at the end for Open question 1 (L2), Open question 8 (did the timer and the Lua hook together cause more than 1 reload, from `heal.log`), and Open question 10 (any stale-instance line in `heal.log`).

## PRIOR WORK

Tickets 04 and 11 are merged, so all heal commands and checks exist. The orchestrator adds their summaries here.

## STEPS

1. Add the `## Self-heal` section. Check: `bin/auspex check skill` passes, and `git diff` shows only added lines in `SKILL.md`.
2. Write `docs/checklists/self-heal.md`. Check: it has items L1 to L6, the 2 WARNING lines and the Records table, and each command in it matches a subcommand in the `# auspex:args=` line of `bin/auspex-heal`.

## CONSTRAINTS

- Warning: do not run any item of the checklist. Do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart, kill or daemon-reload), `hyprctl`, a real `claude` or `auspex-agent` session, or sudo.
- Docs only. No new package. No new resident process. No KDE change.

## DONE WHEN

- `bin/auspex check skill`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after step 2.
- The `horch ledger done` summary says that the operator runs the checklist after the merged work is applied.
