# Vote: fable-creative (2026-12-03)

Judged alone. I did not read another judge's file. I checked the spec claims against the source on main (0f5cdab).

## Decision 1: the self-heal spec

**Pick: B. Approve with listed changes.**

| Option | Score |
|---|---|
| A. Approve as is | 4 |
| B. Approve with listed changes | 9 |
| C. Do not build yet | 3 |

Reasons:

1. The spec obeys both operator decisions: headless agent, user tier only, undo point, mako notification, no sudo, all 4 triggers. It adds no resident daemon.
2. The repair path cannot work as written. `auspex apply` stops on uncommitted manifest source paths (`auspex_git_check`, lib/common.sh:597), and section 9.2 denies `git commit`.
3. The permission profile in 9.2 has 2 ways out of its own limits (change 2). An agent that runs with no operator present needs a tight profile.
4. No fault needs the operator. Each change below follows a pattern that the repo has now, and each is reversible. So C costs a day for no gain.
5. Loop guard, de-duplication, Plasma exit and the bats plan are sound. The debounce and the cheap remedy fix the 2026-12-03 incident with no agent.

### Changes (5)

**Change 1. Let the heal agent commit, and revert the commit on a failed fix.** Sections 9.2, 9.3, 11, R12.
- Fault: `auspex apply` refuses with "uncommitted changes in manifest source paths. Commit them, then run auspex apply". The heal agent may not commit, so its apply always fails.
- Allow `Bash(git -C ~/repos/auspex add*)` and `Bash(git -C ~/repos/auspex commit*)`, as `claude/agent-settings.json` does. Keep the deny on push.
- Prompt: commit only the files you changed, with the message `heal <fault id>`, then run `auspex apply --reason "heal <fault id>"`.
- Before an agent start, the run reads `git status --porcelain` for the manifest source paths. If it is not empty, the run starts no agent and notifies only.
- On a failed fix, the run does `auspex undo --to <n>`, then `git revert --no-edit` for each heal commit of the attempt. Without the revert, the next operator apply installs the failed fix again.

**Change 2. Tighten `claude/heal-settings.json`.** Section 9.2, `bin/auspex-check-heal`.
- `Bash(hyprctl -i *)` allows `hyprctl -i 0 dispatch exec <any command>` and `dispatch exit`. Replace it with exact read commands and reload: `hyprctl -i * -j configerrors`, `hyprctl -i * -j clients`, `hyprctl -i * -j monitors`, `hyprctl -i * reload`. Deny `Bash(hyprctl * dispatch*)` and `Bash(hyprctl * keyword*)`.
- Deny `Bash(auspex apply*--force*)`, `Bash(auspex apply*--adopt*)` and `Bash(auspex undo*--force*)`. `auspex apply` already stops on drift (bin/auspex-apply:86), and only `--force` overwrites a hand edit. This closes Open question 3 with a hard guard.
- Deny `Edit` and `Write` on `claude/**`, `agent/**`, `hooks/**`, `bin/**`, `lib/**`, `manifest/**` and `tests/**` in the repo. With these paths open, the agent can widen its own profile or put code in a hook, and the next apply runs it.
- Replace `Bash(systemctl --user restart *)` with 1 row for each unit in the auspex unit list.
- `bin/auspex-check-heal` tests each row of this change.

**Change 3. Limit the `hyprctl reload` cheap remedy.** Sections 6, 7.2, 8, R8.
- Fault: the reload has no limit, and the reload itself fires `config.reloaded`, which kicks. A fault that stays (given-up, hand edit) gets a Hyprland reload on each timer run: 48 reloads in 24 h.
- Run the reload at most 1 time for each fault id in 24 h, the same rule as for `unit-failed`. Write it in `heal/faults/<fault id>.json`.
- The run drops a `hypr-reload` trigger line that comes in the 5 s after its own reload, as it drops its own `apply:<n>` lines.
- Add 1 bats test: a fault that never clears gets 1 `reload` call in 3 runs.

**Change 4. `apply-drift` is notify only. It never starts the agent.** Sections 4.3, 7.3, 12.1, 18.
- With drift, `auspex apply` refuses, so the agent can do nothing except `--force` over the live file. The operator and apps change live files in normal use. Each such change costs 1 agent start for no repair.
- The run sends 1 notification for each target in 24 h: `auspex found a changed file: <target>. Keep it: auspex apply --adopt <target>. Replace it: auspex apply --force`.
- When drift exists and another fault needs the agent, the run starts no agent, because the agent's apply cannot run. The notification says so.

**Change 5. "Fixed" also means no new check failure.** Sections 10, 11, R11.
- Fault: the agent can clear a config error by removing the part that fails, for example the binds. The probe is then clean, and the desktop has no keys.
- The run runs `bin/auspex check --no-display` before and after an agent attempt. This is only for agent attempts, never for the timer run with no fault.
- A check that passed before and fails after gives `not-fixed`, and the run undoes the attempt.
- Add 1 bats test with a stub agent that clears the fault and makes 1 check fail.

## Decision 2: parked worktree T-8 of run herdr-desktop

**Pick: A. Trash it.**

| Option | Score |
|---|---|
| A. Trash it | 9 |
| B. Save a patch, then trash | 6 |
| C. Keep it | 2 |

Reasons:

1. The worktree has 2 changed files and 0 commits of its own: `agent/skills/auspex/SKILL.md` (1 changed line) and `agent/skills/auspex/reference/hyprland.md` (33 added lines, 2 removed lines). It has no checklist file.
2. Main has each part of the draft from T-13: the "herdr desktop", "Keys list" and "Tiling layout" sections and `docs/checklists/herdr-desktop.md`. The differences are wording only.
3. The draft is 24 commits behind main and keeps an old paragraph that main replaced (the exec rule `[workspace 1 silent] herdr-app`). To apply the patch later is a risk, not a help.
4. The trash keeps a ref for 30 days. That is enough for the operator to look. A patch file in `ai_docs/` is 1 more file that nobody reads.
5. C keeps run herdr-desktop open for no gain. The operator's rule for the night is to decide and move forward.
