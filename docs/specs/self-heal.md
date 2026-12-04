# Spec: auspex repairs the desktop by itself

- Status: draft for build
- Ticket: ai_docs/plans/self-heal/spec-ticket.md
- Brief: ai_docs/plans/self-heal/brief.md (the operator's decisions; this spec does not change them)
- Base specs: docs/specs/herdr-desktop.md (format, herdr-desktop.service), the apply/undo generation model in lib/common.sh
- Machine facts date: 2026-12-03

## Committee changes (2026-12-03)

A judge committee approved this spec with changes (3 of 3 votes: B). This revision applies the 3 changes that 2 or more judges listed:

1. **Commit and revert.** `auspex apply` refuses uncommitted manifest source paths (`auspex_git_check` in `lib/common.sh`). So the heal agent now commits only the files it changed, with the message `heal <fault id>`, and never pushes. A run does not start the agent when the operator has uncommitted changes in manifest source paths. A failed fix is undone, its commits are reverted, and its diff is saved to `agent.patch`. Sections 7.3, 9.2, 9.3, 11, 12, 18.
2. **Narrow agent permissions.** The agent cannot edit the code that apply runs or deploys (`claude/**`, `hooks/**`, `bin/**`, `lib/**`, `agent/**`, `.claude/**`, `systemd/user/auspex-heal*`). `hyprctl` is limited to `configerrors`, `reload` and `instances`. `auspex apply --force` and `--adopt` are denied. Section 9.2.
3. **apply-drift is notify-only.** A hand edit or a changed hash of a target gives state `hand-edit`, 1 notification and no agent. Only a missing target goes to the agent. Sections 4.3, 7.2, 12.

Notes that 1 judge each gave are in the **Verify at build** lines (sections 4.1, 6, 7.2, 9.2, 10) and in Open questions 6 to 10. They do not change the design.

## 0. Terms

- **Fault**: a problem that a probe finds. Each fault has a class, a subject and a text.
- **Fault id**: `<class>:<sha256 of class + subject + normalized text, first 12 hex>`. The same fault gives the same id on each run.
- **Probe**: a cheap, read-only test for one fault class. A probe does not start an agent and does not change a file.
- **Heal run**: 1 run of `auspex heal run`. It runs the probes, tries the remedies, and writes the report.
- **Kick**: a trigger's request for a heal run (`auspex heal kick <trigger>`). A kick is cheap. It does not run probes by itself.
- **Cheap remedy**: a fixed remedy with no agent, for example `hyprctl reload`.
- **Heal agent**: `bin/auspex-agent --heal`, a headless Claude session that can edit user-tier files.
- **Heal generation**: a generation that the heal agent made with `auspex apply` (`actor: "agent"` in meta.json).
- **User tier / system tier**: as in the auspex skill. User tier is under `~` and uses `auspex apply`/`auspex undo`. System tier needs sudo and uses `auspex system prepare|apply`.

## 1. Requirements summary

| ID | Requirement | Section |
|---|---|---|
| R1 | 4 probes find the 4 fault classes, with no live Hyprland env var | 4 |
| R2 | Every trigger is a kick; 1 heal run at a time for the whole machine | 5, 6 |
| R3 | After every `auspex apply` and `auspex undo`, a post hook kicks | 5.1 |
| R4 | A Lua hook on `config.reloaded` kicks, also after a hand edit | 5.2 |
| R5 | `OnFailure=` on auspex user units kicks | 5.3 |
| R6 | A systemd user timer kicks every 30 min and 5 min after boot | 5.4 |
| R7 | A fault must persist after a debounce and a cheap remedy before an agent starts | 7 |
| R8 | Loop guard: heal lock, per-fault cooldown, maximum attempts, then notify only | 8 |
| R9 | The heal agent repairs user-tier files only, through `auspex apply`, and never runs sudo | 9 |
| R10 | A system-tier fault gives `auspex system prepare <step>` and a notification, never a repair | 9.4 |
| R11 | "Fixed" means the same probe runs again and the fault id is gone | 10 |
| R12 | On a failed fix, auspex undoes the heal generations of that attempt and notifies | 11 |
| R13 | Each repair or failed repair sends 1 mako notification that says what broke and what changed | 12 |
| R14 | Reports go to `~/.local/state/auspex/heal/`; `auspex heal status` and `auspex heal log` read them | 12 |
| R15 | `auspex heal off` stops all heal runs; `auspex heal on` starts them again | 13 |
| R16 | Outside Hyprland (KDE Plasma) a heal run does nothing and exits 0 | 14 |
| R17 | No new resident daemon; only oneshot units, a timer, hooks and `bin/auspex-agent` | 3 |
| R18 | bats tests run with stub `hyprctl`, `systemctl`, `notify-send`, `auspex-agent` and no display | 17 |

Each requirement has its acceptance test in its section, in a line that starts with **Accept:**.

## 2. Repo layout (new and changed)

```
bin/auspex-heal                          new   subcommands: kick, run, check, status, log, off, on
bin/auspex-agent                         change   new mode --heal (section 9.1)
bin/auspex-check-heal                    new   static check of the heal units and settings (section 17)
lib/heal.sh                              new   probes, fault ids, state files, the guard
claude/heal-settings.json                new   permission profile for the heal agent (section 9.2)
agent/heal-prompt.md                     new   the fixed part of the agent prompt (section 9.3)
systemd/user/auspex-heal.service         new   Type=oneshot, runs auspex heal run
systemd/user/auspex-heal.timer           new   OnBootSec=5min, OnUnitActiveSec=30min
systemd/user/auspex-heal-kick@.service   new   OnFailure= target; runs auspex heal kick unit-failed:%i
systemd/user/herdr-desktop.service       change   add OnFailure=auspex-heal-kick@%n.service
systemd/user/auspex-update-check.service change   add OnFailure=auspex-heal-kick@%n.service
config/hypr/hyprland.lua                 change   hl.on("config.reloaded", ...) near the top (section 5.2)
hooks/post-apply.d/90-heal-kick          new
hooks/post-undo.d/90-heal-kick           new
hooks/post-apply.d/20-systemd-user       change   also enable --now auspex-heal.timer
manifest/user.tsv                        change   rows in section 15
tests/heal.bats                          new
tests/fixtures/heal/                     new   stub commands and canned probe output
agent/skills/auspex/SKILL.md             change   short "Self-heal" part: how to read reports, how to turn it off
```

No other file changes. The KDE Plasma config files do not change.

## 3. Machine facts (2026-12-03)

These facts drive the design. The build must verify each one again.

| Fact | Effect on the design |
|---|---|
| In a herdr pane `HYPRLAND_INSTANCE_SIGNATURE` is not set. `hyprctl configerrors` then prints "HYPRLAND_INSTANCE_SIGNATURE not set!". | The probes must not use the env var. They find the instance with `hyprctl instances -j`. |
| `hooks/post-apply.d/10-reload-hyprland` exits 0 with no reload when the env var is empty. | This is the most likely root cause of the 2026-12-03 incident: apply ran from a herdr pane, Hyprland auto-reloaded between 2 writes, and no final reload came. Section 7.2 makes `hyprctl reload` the first cheap remedy. The fix of 10-reload-hyprland itself is not in this spec (section 18). |
| `hyprctl instances -j` gives `[{"instance": "<sig>", "time": ..., "pid": ..., "wl_socket": "wayland-1"}]`. | The probe uses the newest entry by `time`, and passes `-i <sig>` to every hyprctl call. |
| `hyprctl -i 0 -j configerrors` with no errors gives `[ "" ]` (1 empty string). | A config fault exists only when the array has a non-empty string. |
| `systemctl --user show-environment` has `HYPRLAND_INSTANCE_SIGNATURE`, `WAYLAND_DISPLAY`, `XDG_CURRENT_DESKTOP`. | A unit can read these, but the value can be stale after a Hyprland restart. The probe still uses `hyprctl instances -j`. |
| `systemctl --user --failed` lists 2 transient units that are not auspex: `app-…expressvpn…@….service` and `app-steam@….service`. | The unit probe reads only the auspex unit list (section 4.2). It never acts on `app-*` units. |
| `auspex_lock` takes `$AUSPEX_STATE/lock` with `flock -n` and stops with "another apply or undo holds ..." when the lock is held. Hooks run while apply holds this lock. | A post hook must not run apply. It only kicks, and the kick starts the unit with `--no-block`. |
| `bin/auspex-agent --headless` uses `claude/headless-settings.json` and `--disallowedTools "Edit,Write,NotebookEdit"`. | Headless mode cannot repair a file. The heal agent needs its own mode and profile (section 9). |
| `bin/auspex check` runs bats for some checks (`auspex-check-timer` needs bats). | The timer must not run the full `auspex check`. Only the probes in section 4 run on each heal run. |
| `~/.local/state/auspex/` holds `generations/`, `lock`, `migrations/`, `owned/`, `rendered/`, `reports/`, `system-steps/`, `targets.tsv`. | The heal state goes in a new `heal/` directory. |

## 4. Fault classes and probes (answers brief question 1)

`auspex heal check` runs all 4 probes, prints 1 line per fault (`<fault id>\t<class>\t<subject>\t<text>`), and exits 1 if there is a fault, 0 if not. It takes less than 2 s on this machine and makes no change.

| Class | Probe | Fault when | Subject | Tier |
|---|---|---|---|---|
| `hypr-config` | `hyprctl -i <sig> -j configerrors` | the array has a non-empty string | the file named in the error, else `hyprland.lua` | user |
| `unit-failed` | `systemctl --user is-failed <unit>` for each unit in the auspex unit list | the state is `failed` | the unit name | user |
| `apply-drift` | compare each copy/render target in `targets.tsv` with the latest generation (sha256) | a managed target is missing (`missing`), or its hash differs from the generation (`hand-edit`) | the target path | user |
| `system-step` | `bin/auspex-check-system-steps` | it exits with a fail | the step name | system |

### 4.1 hypr-config

- Find the instance: `hyprctl instances -j`, take the entry with the highest `time`. No entry: the probe gives no fault and the run ends with "no Hyprland instance" (section 14).
- Normalize the text: remove line and column numbers, so that a move of the error inside the file gives the same fault id.
- **Verify at build:** a stale Hyprland instance (its pid is not alive) or a failed socket call of `hyprctl -i <sig>` counts as "no Hyprland" (section 14). It is not a `hypr-config` fault.

### 4.2 unit-failed

- The auspex unit list is every `systemd/user/*.service` file in the repo, plus `herdr-desktop.service`. It is not the output of `systemctl --user --failed`.
- `auspex-heal.service` and `auspex-heal-kick@.service` are not in the list, so a failed heal run never heals itself.
- The probe also adds the last 20 lines of `journalctl --user -u <unit> -n 20 --no-pager` to the agent text. The probe does not use them in the fault id.

### 4.3 apply-drift

- This catches a half-written apply, as in the incident: a target that apply did not finish.
- The probe gives the drift a kind in the fault text: `missing` or `hand-edit`.
- `missing`: the target does not exist. Only this kind goes through 7.1 and 7.3 to the agent.
- `hand-edit`: the target exists and its hash differs from the generation. The cause can be an operator hand edit or a program that rewrote the file. The run never starts the agent for it. The fault state is `hand-edit`, and the run sends 1 notification (section 12.1). The fault gets no further notification while its state is `hand-edit`. A new notification comes only when the probe no longer finds the fault and later finds it again.
- **Verify at build:** whether `bin/auspex-check-apply` already does this compare in less than 2 s. If yes, the probe calls it in place of new code.

### 4.4 system-step

- A system-tier fault never starts a repair. Section 9.4.

### 4.5 Text that goes to the agent

The heal run writes `heal/<run ts>-<fault id>/input.md` and gives its path to the agent. It holds:

1. The fault: class, subject, fault id, the full probe output.
2. The trigger list of this run (section 6).
3. The last 3 generations: number, kind, actor, reason, target paths (from `meta.json`).
4. `git -C ~/repos/auspex status --short` and `git log --oneline -5`.
5. For `hypr-config`: the error text and the 20 lines around the named line of the named file.
6. For `unit-failed`: `systemctl --user status <unit>` and the journal lines.
7. The earlier attempts for this fault id (from the fault state file), with their outcome.

The input contains no environment values, no secrets and no files outside `~/repos/auspex`, `~/.config` and `~/.local/state/auspex`.

**Accept (R1):** `tests/heal.bats` gives each probe canned stub output and checks the printed fault lines:
- `configerrors` `[""]` gives no fault. `["equator.lua:1: cannot open ..."]` gives 1 `hypr-config` fault.
- The same error text at another line number gives the same fault id.
- `HYPRLAND_INSTANCE_SIGNATURE` is unset in the test, and the stub `hyprctl` fails if it is called without `-i`.
- `is-failed` `failed` for `herdr-desktop.service` gives 1 `unit-failed` fault. A failed `app-steam@x.service` in the `--failed` list gives no fault.

## 5. Triggers (operator decision 2: all 4)

Every trigger does the same 1 thing: `auspex heal kick <trigger>`. The kick:

1. Exits 0 at once if self-heal is off (section 13) or the desktop is not Hyprland (section 14).
2. Appends `<iso time>\t<trigger>` to `heal/triggers`.
3. Runs `systemctl --user start --no-block auspex-heal.service`.

A kick never runs a probe and never waits. It always exits 0, so it cannot break apply, undo, Hyprland or a unit.

### 5.1 After apply and undo (R3)

`hooks/post-apply.d/90-heal-kick` and `hooks/post-undo.d/90-heal-kick` run `auspex heal kick apply:<gen>` or `undo:<gen>`.

- They are last (`90-`), so `10-reload-hyprland` has run before them.
- They kick also when `AUSPEX_ACTOR=agent`. The heal run itself drops that kick (section 6), so a heal generation does not start a new heal run. A generation that another agent (not the heal agent) made gets its normal check.

**Accept (R3):** in bats, `auspex apply` with a stub `systemctl` records `start --no-block auspex-heal.service`, and `heal/triggers` has 1 `apply:<n>` line. With `heal.off` present, the stub records nothing.

### 5.2 Lua hook on Hyprland config reload (R4)

In `config/hypr/hyprland.lua`, near the top, before the first `dofile`:

```lua
-- Self-heal: ask auspex to check the config after each reload, also after a hand edit.
-- This must stay before the first dofile, so that a failed dofile does not stop it.
hl.on("config.reloaded", function()
  hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/auspex heal kick hypr-reload")
end)
```

- The hook is before `dofile(config_dir .. "agent-binds.lua")` and `dofile(config_dir .. "equator.lua")`. In the incident the `equator.lua` dofile failed; a hook below it would not register.
- `hl.exec_cmd` returns at once. The kick starts the unit with `--no-block`, so a reload never waits for a heal run.
- **Verify at build:** whether `config.reloaded` fires when the config has an error. If it does not fire, the kick from the post-apply hook (5.1) and the timer (5.4) still find the fault. Write the result in the build report. See Open question 1.

**Accept (R4):** `bin/auspex-check-heal` checks that `hyprland.lua` has `hl.on("config.reloaded"` on a line before the first `dofile(`. Live test L2.

### 5.3 systemd OnFailure (R5)

`systemd/user/auspex-heal-kick@.service`:

```ini
[Unit]
Description=Ask auspex self-heal to look at %i

[Service]
Type=oneshot
ExecStart=%h/.local/bin/auspex heal kick unit-failed:%i
```

`herdr-desktop.service` and `auspex-update-check.service` get, in `[Unit]`:

```ini
OnFailure=auspex-heal-kick@%n.service
```

- `auspex-heal.service` has no `OnFailure=`.
- `herdr-desktop.service` has `Restart=always` with `StartLimitBurst=5` in 60 s. `OnFailure=` fires only when systemd stops the restarts. A crash that a restart fixes is not a fault.

**Accept (R5):** `systemd-analyze --user verify` passes on the 3 unit files. In bats, `auspex heal kick unit-failed:herdr-desktop.service` adds 1 trigger line. Live test L3.

### 5.4 Timer (R6)

`systemd/user/auspex-heal.timer`:

```ini
[Unit]
Description=Periodic auspex self-heal check

[Timer]
OnBootSec=5min
OnUnitActiveSec=30min
RandomizedDelaySec=2min

[Install]
WantedBy=timers.target
```

`systemd/user/auspex-heal.service`:

```ini
[Unit]
Description=auspex self-heal run

[Service]
Type=oneshot
ExecStart=%h/.local/bin/auspex heal run
TimeoutStartSec=20min
Nice=10
```

- The timer starts the service directly, with no kick, so its trigger is `timer`. `auspex heal run` writes the `timer` trigger line itself when `heal/triggers` has no new line.
- `20-systemd-user` enables `auspex-heal.timer` with `enable --now`, as it does for `auspex-update-check.timer`.

**Accept (R6):** `systemd-analyze --user verify` passes. `bin/auspex-check-heal` checks `OnUnitActiveSec=30min` and `WantedBy=timers.target`. Live test L1 sees the timer in `systemctl --user list-timers`.

## 6. De-duplication: 1 agent per fault (answers brief question 3)

4 triggers can fire for 1 fault. For example: apply writes `hyprland.lua` (Lua reload kick), the post-apply hook kicks, and the timer fires 1 minute later. The design runs only 1 agent:

1. **1 unit.** All kicks start the same `auspex-heal.service`. systemd does not start a second copy of a oneshot unit while it is active; a start request merges into the running job.
2. **1 lock.** `auspex heal run` takes `heal/lock` with `flock -n`. If the lock is held, it exits 0. This also covers a manual `auspex heal run`.
3. **Drain the triggers.** At start, the run moves `heal/triggers` to `heal/<run ts>/triggers` and works with that list. Kicks that come during the run go to a new `heal/triggers`. Before it exits, the run looks at `heal/triggers`. If it has a line that is not from the heal agent, the run does 1 more pass (probes only, then the normal flow). At most 1 more pass.
4. **Drop own kicks.** A trigger line `apply:<n>` or `undo:<n>` for a generation that this run made is dropped.
5. **Per-fault state.** `heal/faults/<fault id>.json` holds `first_seen`, `last_seen`, `attempts` (a list of `{time, run, outcome}`), and `state` (`open`, `fixed`, `given-up`, `system`). A fault with an agent attempt in its cooldown is not given to an agent again (section 8).
6. **Wait for apply.** If `$AUSPEX_STATE/lock` is held (an apply or undo runs now), the run waits up to 60 s for it with `flock -w 60 -s`, then probes. If it is still held, the run exits 0 and the next kick or timer tries again.
   - **Verify at build:** after the shared `flock -w 60 -s` succeeds, the run releases `$AUSPEX_STATE/lock` at once. It does not hold the lock while it probes or while the agent runs. Otherwise the agent's own `auspex apply` (`flock -n`) fails with "another apply or undo holds ...".

**Accept (R2):** bats starts 3 `auspex heal run` at the same time with a stub `auspex-agent` that sleeps 2 s and counts calls. The count is 1. A second test adds 4 trigger lines of different kinds for 1 fault and checks 1 agent call and 1 report.

## 7. When an agent start is worth it (answers brief question 7, part 1)

A heal run does these steps for each fault, in this order. It stops at the first step that clears the fault.

### 7.1 Debounce

Wait 10 s, then probe again. Transient faults clear by themselves, for example a reload between 2 writes of 1 apply. Faults that clear here are written to `heal.log` as `transient` and get no notification.

### 7.2 Cheap remedies (no agent)

| Class | Cheap remedy |
|---|---|
| `hypr-config` | `hyprctl -i <sig> reload`, wait 2 s, probe again. |
| `unit-failed` | `systemctl --user reset-failed <unit>` then `systemctl --user restart <unit>`, wait 5 s, probe again. Only once per fault per 24 h. |
| `apply-drift` | none. A `hand-edit` drift stops here: notify only, state `hand-edit` (section 4.3). A `missing` drift goes to 7.3. |
| `system-step` | none |

**Verify at build:** the run does the `hyprctl reload` remedy at most 1 time per fault id in 24 h, as the `unit-failed` remedy does. The run records the remedy in `heal/faults/<fault id>.json`.

In the incident, step 7.2 alone would have fixed the fault: the files were correct, and only a reload was missing. A fault that a cheap remedy fixes gets a short notification ("auspex reloaded Hyprland: equator.lua error is gone") and a report, but no agent.

### 7.3 Agent

Only a user-tier fault that persists after 7.1 and 7.2, and that the guard (section 8) allows, starts the heal agent.

Before the agent starts, the run checks the repo: `git -C ~/repos/auspex status --porcelain -- manifest/user.tsv <manifest source paths>`, the same paths as `auspex_git_check` in `lib/common.sh`. If this gives any line, the operator has uncommitted work there. The run does not start the agent. It sends 1 notification (outcome `repo busy`, section 12.1), writes the outcome to `heal.log`, and does not count an attempt. The next run tries again.

**Accept (R7):** bats with a stub `hyprctl` whose `configerrors` gives an error on the first call and `[""]` on the second: no `reload`, no agent call, 1 `transient` line. A stub that clears after `reload`: 1 `reload` call, no agent call, 1 notification. A stub that never clears: 1 agent call.

## 8. Loop guard (answers brief question 2)

| Guard | Value | Where |
|---|---|---|
| Run lock | `flock -n heal/lock`; a held lock means exit 0 | section 6 |
| 1 agent per run | a run starts the agent for at most 1 fault. Other faults go into the same agent input as "also seen" and wait for the next run. | `auspex heal run` |
| Cooldown per fault | no new agent attempt for a fault id less than 30 min after its last attempt | `heal/faults/<id>.json` |
| Maximum attempts | 2 agent attempts per fault id in 24 h. After that the state is `given-up`. | same |
| Given up | probes still run, but the fault gets notify only, at most 1 notification per fault per 24 h | same |
| Daily cap | at most 6 agent starts in 24 h for all faults together, then notify only | `heal/agent-starts` (1 line per start) |
| Agent time limit | `timeout 15m` around the agent | `auspex heal run` |
| No recursion | the heal agent runs with `AUSPEX_HEAL_RUN=<run id>`. A kick with this env var set records the trigger but does not start the unit. | `auspex heal kick` |

A fault that is `fixed` and comes back starts a new count only after 24 h. Before that, a return counts as a failed attempt. This stops a loop where the agent fixes a fault and a later event breaks it again in the same way.

**Accept (R8):** bats with a fault that never clears and a fake clock (`AUSPEX_HEAL_NOW`):
- run 1 at t=0 starts the agent.
- run 2 at t=10 min does not (cooldown).
- run 3 at t=40 min does.
- run 4 at t=80 min does not (`given-up`) and sends 1 notification.
- run 5 at t=90 min sends no notification.

A seventh fault in 24 h gets no agent.

## 9. The heal agent (operator decision 1: fix user tier, notify)

### 9.1 `bin/auspex-agent --heal`

A new mode next to `--here`, `--window` and `--headless`:

```
auspex-agent --heal --prompt-file <input.md> --report <report.md>
```

- It runs `claude -p --settings ~/.config/auspex/claude/heal-settings.json "<prompt>"` in `~/repos/auspex`, with `AUSPEX_ACTOR=agent`, `AUSPEX_HEAL_RUN=<run id>`, and the output to the report.
- The prompt is `agent/heal-prompt.md` followed by the input file text.
- It does not pass `--disallowedTools "Edit,Write,NotebookEdit"`. The settings file limits what it can write.
- `--headless` does not change. The update check still cannot edit.

### 9.2 `claude/heal-settings.json`

Allow:
- `Read` everywhere. `Edit` and `Write` only on `~/repos/auspex/**`, less the deny list below.
- `Bash(auspex apply*)`, `Bash(auspex undo*)`, `Bash(auspex check*)`, `Bash(auspex heal check*)`, `Bash(auspex plan*)`, `Bash(auspex system prepare*)`.
- `Bash(hyprctl -i * configerrors*)`, `Bash(hyprctl -i * -j configerrors*)`, `Bash(hyprctl -i * reload*)`, `Bash(hyprctl instances*)`. No other `hyprctl` form.
- `Bash(systemctl --user status*)`, `Bash(systemctl --user is-failed*)`, `Bash(systemctl --user restart *)`, `Bash(journalctl --user*)`.
- `Bash(git -C ~/repos/auspex status*)`, `Bash(git -C ~/repos/auspex diff*)`, `Bash(git -C ~/repos/auspex log*)`, `Bash(git -C ~/repos/auspex add *)`, `Bash(git -C ~/repos/auspex commit -m "heal *)`.

Deny (in addition to `claude/deny.json`):
- `Bash(sudo*)`, `Bash(auspex system apply*)`, `Bash(auspex system undo*)`.
- `Bash(auspex apply* --force*)`, `Bash(auspex apply* --adopt*)`.
- `Bash(hyprctl* dispatch*)`, `Bash(hyprctl* keyword*)`, `Bash(hyprctl* eval*)`.
- `Bash(git * push*)`, `Bash(git * add -A*)`, `Bash(git * add .*)`, `Bash(git * add --all*)`, `Bash(git * commit* -a*)`, `Bash(git * commit* --amend*)`, `Bash(git * reset*)`, `Bash(git * checkout*)`, `Bash(git * revert*)`.
- `Edit` and `Write` on `~/repos/auspex/system/**`, `~/repos/auspex/packages/**` and `~/.config/**`.
- `Edit` and `Write` on `~/repos/auspex/claude/**`, `~/repos/auspex/hooks/**`, `~/repos/auspex/bin/**`, `~/repos/auspex/lib/**`, `~/repos/auspex/agent/**`, `~/repos/auspex/.claude/**` and `~/repos/auspex/systemd/user/auspex-heal*`.

Why the repo code is denied: `auspex apply` runs the repo hooks and deploys `claude/*.json`. An agent that can edit them can run any code on the next apply, or widen its own permissions. So the agent can change only config that apply deploys, not the code that runs apply or the agent.

`~/.config/**` is denied on purpose. The agent changes the repo, then `auspex apply` writes `~/.config`. So every change has a generation and `auspex undo` reverts it (operator decision 1: "each repair makes an undo point").

**Commits.** `auspex apply` refuses uncommitted changes in manifest source paths (`auspex_git_check` in `lib/common.sh`). So the agent must commit before it applies:
- It adds only the files that it changed, by name.
- It commits with the message `heal <fault id>`.
- It never pushes, amends, resets or reverts. Only the heal run reverts (section 11).
- The run starts the agent only when the manifest source paths are clean (section 7.3). So a heal commit never holds operator work.

**Verify at build:** limit `systemctl --user restart` to the auspex unit list (section 4.2), with 1 allow rule per unit, in place of `Bash(systemctl --user restart *)`.

### 9.3 `agent/heal-prompt.md` (fixed part, summary)

The prompt tells the agent:
- You are auspex self-heal. 1 fault is in the input. Fix only that fault.
- Change files only in `~/repos/auspex`. Make the smallest change. Do not edit `claude/`, `hooks/`, `bin/`, `lib/`, `agent/`, `.claude/` or the `auspex-heal` units; if the fix needs them, write `RESULT: not-fixed` and say why.
- Commit only the files you changed: `git -C ~/repos/auspex add <file>...`, then `git -C ~/repos/auspex commit -m "heal <fault id>"`. Never push.
- Then run `auspex apply --reason "heal <fault id>"`. Never pass `--force` or `--adopt`.
- If the fault comes from an operator hand edit, do not change that edit. Write "hand edit, not changed" and stop.
- Never run sudo. If the fault needs a system step, run `auspex system prepare <step>` and stop.
- At the end, run `auspex heal check` and write the result.
- The last lines of your output are `RESULT: fixed|not-fixed|system|hand-edit` and `CHANGED: <file list or none>`.

### 9.4 System-tier faults (R10)

For a `system-step` fault, or when the agent ends with `RESULT: system`:
- The run (or the agent) runs `bin/auspex system prepare <step>`. This writes the step file and does not apply it.
- The notification says: "auspex: system step <step> needs you. Run: auspex system apply <step>".
- The fault state is `system`. It gets no further agent attempt until the probe no longer finds it.

`lib/system-steps.sh` already stops `auspex system apply` when `AUSPEX_ACTOR=agent`, so a mistake in the settings file still cannot run sudo.

**Accept (R9, R10):**
- `bin/auspex-check-heal` checks that `heal-settings.json` denies `Bash(sudo*)`, `Bash(auspex system apply*)`, `--force`, `--adopt`, `git push` and the `hyprctl` `dispatch`, `keyword` and `eval` forms. It checks that `Edit`/`Write` are allowed only under `~/repos/auspex/**`, and denied on `claude/**`, `hooks/**`, `bin/**`, `lib/**`, `agent/**`, `.claude/**` and `systemd/user/auspex-heal*`. It checks that no allow rule matches `hyprctl -i *` with no subcommand.
- bats checks that `auspex-agent --heal --dry-run` prints a `claude -p --settings .../heal-settings.json` line, with no `--disallowedTools`, and with `AUSPEX_ACTOR=agent`.
- bats with a `system-step` fault checks that a stub `auspex-system-prepare` is called, the agent is not, and the notification text has "auspex system apply".

## 10. What "fixed" means (answers brief question 4)

After the agent exits, the heal run (not the agent) runs the same probe again, after a 10 s settle wait.

- **Fixed:** the fault id is not in the probe output, and no new fault of the same class is there that was not there before the attempt.
- **Not fixed:** the fault id is still there, or the attempt made a new fault.

The agent's `RESULT:` line goes in the report, but the run does not trust it. Only the probe decides.

**Verify at build:** "fixed" also needs no new failure of `auspex check --no-display`. The run runs it before and after the attempt, and a check that passed before and fails after makes the outcome `not-fixed`. Measure its time; if it is too slow for each run, record that in the build report.

**Accept (R11):** bats with a stub agent that prints `RESULT: fixed` but leaves the stub fault in place: the outcome is `not-fixed`. A stub agent that clears the fault and adds a new `unit-failed` fault: the outcome is `not-fixed`.

## 11. On a failed fix (answers brief question 5)

**Decision: undo the heal generations and revert the heal commits of this attempt, then notify.**

- The run reads the generation number and the repo `HEAD` before and after the agent.
- If the agent made heal generations (actor `agent`, reason starts with `heal <fault id>`) and the fix failed, the run runs `auspex undo --to <number before>`.
- The run saves the agent diff (`git diff <HEAD before> HEAD`, plus any uncommitted change the agent left) to `<run ts>/<fault id>/agent.patch`.
- The run then runs `git revert --no-edit` on each heal commit of this attempt (message `heal <fault id>`, after `<HEAD before>`), newest first. It drops any uncommitted change the agent left in the files it changed. So the repo tree is the same as before the attempt, and the next operator `auspex apply` does not deploy the failed change.
- It does not undo a generation or revert a commit that the agent did not make. If the operator applied or committed during the attempt, the run does no undo and no revert. The notification says "not undone", and the report lists the heal commits for the operator.
- If `git revert` fails (a conflict), the run runs `git revert --abort`, does not change the tree further, and notifies with "not undone". The patch file is still saved.

Trade-off:

| Option | For | Against |
|---|---|---|
| Undo and revert (chosen) | The desktop and the repo go back to the last state that the operator made. A failed fix cannot add a second fault on top of the first, and the next operator apply cannot deploy it. Each next attempt starts from the same place. | A partial fix that helped a little is lost from `~` and from the tree; only `agent.patch` and the revert commits keep it. The original fault stays until the operator acts. The git log gets 2 commits per failed attempt. |
| Keep files and notify | A partial fix stays live. The operator can see the agent's change on the desktop. | The desktop is now in a state that nobody chose and nobody tested. A second attempt works on top of the first. The loop guard has to count changes that it did not make. |

The undo choice keeps the rule "an agent change has an undo point" true in a strong form: a failed agent change is already undone. The operator can still bring it back with `git apply <run ts>/<fault id>/agent.patch`, a commit and `auspex apply`.

**Accept (R12):** bats with a temp git repo and a stub agent that makes 1 heal commit and 1 heal generation and does not clear the fault: the run calls `auspex undo --to <n>`, the last generation is kind `undo`, `git log -1` is a revert of the `heal <fault id>` commit, the tree equals the tree before the attempt, and `agent.patch` holds the agent diff. With an operator generation or an operator commit between the 2 points: no undo, no revert, and the notification has "not undone".

## 12. Notifications and reports (answers brief question 6)

### 12.1 Notification (R13)

1 `notify-send` per outcome, app name `auspex`. It goes through mako, so it uses the theme in `config/mako/config`.

| Outcome | Urgency | Text |
|---|---|---|
| fixed by cheap remedy | low | `auspex fixed: <what broke>. <what it did>.` |
| fixed by agent | normal | `auspex fixed: <what broke>. Changed: <files> (commit heal <fault id>). Undo: auspex undo` |
| not fixed, undone | critical | `auspex could not fix: <what broke>. Its change is undone and reverted. Report: auspex heal log` |
| not fixed, not undone | critical | `auspex could not fix: <what broke>. Not undone: you changed the repo during the attempt. Report: auspex heal log` |
| given up | critical | `auspex stopped trying: <what broke>. Report: auspex heal log` |
| system step | critical | `auspex: system step <step> needs you. Run: auspex system apply <step>` |
| hand edit | normal | `auspex: <file> differs from the last apply (hand edit?). Not changed. Report: auspex heal log` |
| repo busy | normal | `auspex found: <what broke>. Not fixed: the repo has uncommitted changes. Commit them, then auspex heal run` |

`<what broke>` is 1 line, at most 80 characters, from the probe text. If `notify-send` fails, the run writes the text to the journal and goes on.

### 12.2 Reports (R14)

```
~/.local/state/auspex/heal/
  lock                       the run lock
  off                        present = self-heal is off (section 13)
  triggers                   kicks that wait for a run
  heal.log                   1 line per fault per run: time, run id, fault id, step, outcome
  agent-starts               1 line per agent start (daily cap)
  faults/<fault id>.json     the per-fault state
  <run ts>/                  1 directory per run that found a fault
    triggers                 the drained trigger list
    probe-before.txt
    <fault id>/input.md      the text given to the agent
    <fault id>/agent.md      the agent output
    <fault id>/agent.patch   the agent diff, saved before a revert (failed fix only)
    <fault id>/probe-after.txt
    report.md                the summary: fault, steps, outcome, files changed, commits, generations, undo, revert
```

Runs with no fault write 1 line to `heal.log` and no directory. Run directories older than 30 days are removed at the start of a run.

The operator reads them with:
- `auspex heal status`: on or off, timer next run, open faults with their state and attempts, the last 5 outcomes.
- `auspex heal log [<n>]`: prints `report.md` of the last run, or of run `<n>` in the list.

The heal service also writes its stdout to the journal: `journalctl --user -u auspex-heal`.

**Accept (R13, R14):** bats checks the notification text and urgency for each outcome in 12.1 with a stub `notify-send` that records its arguments. It checks that `auspex heal status` lists 1 open fault after a failed run, and that `auspex heal log` prints the report that has the fault id.

## 13. Turning self-heal off (answers brief question 8)

- `auspex heal off` creates `heal/off` and writes the time and the reason (`--reason`).
- `auspex heal on` removes it.
- With `heal/off`, `auspex heal kick` and `auspex heal run` exit 0 at once and print "self-heal is off".
- `auspex heal check` still works, so the operator can probe by hand.
- The timer and the hooks stay installed. Nothing has to be applied to turn self-heal off or on.
- `AUSPEX_HEAL=0` in the environment has the same effect for 1 command, for example `AUSPEX_HEAL=0 auspex apply`.
- To remove it fully: `systemctl --user disable --now auspex-heal.timer`. The next `auspex apply` enables it again, so `auspex heal off` is the supported way.

**Accept (R15):** bats: after `auspex heal off`, `kick` records no `systemctl` call and `run` starts no probe. After `auspex heal on`, both work again. `AUSPEX_HEAL=0 auspex heal kick x` records no call.

## 14. KDE Plasma (R16)

- `auspex heal kick` and `auspex heal run` exit 0 with "not Hyprland" when `XDG_CURRENT_DESKTOP` does not contain `Hyprland`, or when `hyprctl instances -j` gives an empty list.
- `systemd --user` runs in Plasma too, so the timer fires there. It finds no Hyprland and exits in less than 1 s. It writes 1 line to `heal.log` at most once per day in this case, not on every run.
- The Lua hook exists only in `hyprland.lua`, which Plasma does not read.
- `herdr-desktop.service` has `ExecCondition=` for Hyprland, so it does not fail in Plasma, and `OnFailure=` does not fire.
- No Plasma file changes. `bin/auspex-check-kde-untouched` must still pass.

**Accept (R16):** bats with `XDG_CURRENT_DESKTOP=KDE`: `run` calls no `hyprctl`, `systemctl`, `notify-send` or agent, and exits 0. `bin/auspex-check-kde-untouched` passes after the build. Live test L5.

## 15. Manifest rows

```
claude/heal-settings.json                ~/.config/auspex/claude/heal-settings.json            copy any
systemd/user/auspex-heal.service         ~/.config/systemd/user/auspex-heal.service            copy any
systemd/user/auspex-heal.timer           ~/.config/systemd/user/auspex-heal.timer              copy any
systemd/user/auspex-heal-kick@.service   ~/.config/systemd/user/auspex-heal-kick@.service      copy any
```

`agent/heal-prompt.md` is read from the repo by `bin/auspex-agent` and needs no row. Check the existing rows for `herdr-desktop.service` and `auspex-update-check.service`; they need no new row.

## 16. Cost and noise (answers brief question 7, part 2)

- **Timer:** every 30 min, plus 5 min after boot. A run with no fault costs 4 probes: about 4 small `hyprctl`/`systemctl` calls and 1 hash compare, less than 2 s and no network.
- **Agent starts:** only for a user-tier fault that persists after a 10 s debounce and the cheap remedy, at most 2 per fault per 24 h and 6 for all faults per 24 h. On a normal day this is 0.
- **Notifications:** none for a clean run or a transient fault. 1 per outcome. At most 1 per given-up fault per 24 h.
- **Privacy:** the agent is the same `claude -p` session as `auspex agent`. The input file has only the data in 4.5. Nothing else leaves the machine.

## 17. Tests (answers brief question 9)

### 17.1 bats (R18)

`tests/heal.bats`. `setup` sets `AUSPEX_STATE` to a temp dir, unsets `HYPRLAND_INSTANCE_SIGNATURE`, `WAYLAND_DISPLAY` and `DISPLAY`, sets `XDG_CURRENT_DESKTOP=Hyprland`, sets `AUSPEX_HEAL_DEBOUNCE=0` and `AUSPEX_HEAL_NOW` for a fake clock, and puts `tests/fixtures/heal/bin` first in PATH.

The stubs in `tests/fixtures/heal/bin`: `hyprctl`, `systemctl`, `journalctl`, `notify-send`, `auspex-agent`. The tests use the real `flock`. Each stub appends its arguments to `$BATS_TEST_TMPDIR/calls` and answers from files in `$BATS_TEST_TMPDIR/stub/`, so 1 test can change the answer between calls.

| Test | Covers |
|---|---|
| probe: configerrors `[""]` is no fault; error text is 1 fault; id is stable across line numbers | R1 |
| probe: hyprctl is called with `-i <sig>` from `instances -j`, never without | R1 |
| probe: only auspex units count; failed `app-*` units are ignored | R1 |
| kick: appends a trigger and starts the unit with `--no-block`; always exits 0 | R2 |
| 3 runs at the same time give 1 agent call | R2 |
| post-apply and post-undo hooks kick with `apply:<n>` / `undo:<n>` | R3 |
| `hyprland.lua` has `config.reloaded` before the first `dofile` (through `auspex-check-heal`) | R4 |
| `kick unit-failed:herdr-desktop.service` from the template unit | R5 |
| transient fault: no remedy, no agent, no notification | R7 |
| reload clears fault: no agent, 1 low notification | R7 |
| cooldown, maximum attempts, given-up notify, daily cap with fake clock | R8 |
| own heal generation does not start a new run; `AUSPEX_HEAL_RUN` kick does not start the unit | R8 |
| `auspex-agent --heal --dry-run` command line | R9 |
| system-step fault calls prepare, never the agent | R10 |
| agent says fixed but probe still sees the fault: not-fixed | R11 |
| fixed by agent: 1 commit `heal <fault id>` with only the changed files, no push call | R9 |
| repo with uncommitted manifest source paths: no agent call, 1 `repo busy` notification, no attempt counted | R9 |
| apply-drift `hand-edit`: no agent call, state `hand-edit`, 1 notification; a second run sends none | R9, R13 |
| apply-drift `missing`: goes to the agent | R9 |
| failed fix undoes only heal generations, reverts only heal commits, saves `agent.patch` | R12 |
| notification text and urgency per outcome | R13 |
| status and log read the reports | R14 |
| off, on and `AUSPEX_HEAL=0` | R15 |
| `XDG_CURRENT_DESKTOP=KDE` does nothing | R16 |

`bin/auspex-check-heal` (part of `auspex check`):
- `systemd-analyze --user verify` on the 3 new units and the 2 changed units.
- The timer values.
- The settings deny list.
- The Lua hook position.
- `bats tests/heal.bats`.

It exits 77 when `bats` or `systemd-analyze` is missing, as `auspex-check-timer` does.

### 17.2 Live tests (on the machine, by the build worker or the operator)

1. **L1:** after `auspex apply`, `systemctl --user list-timers auspex-heal.timer` shows the next run, and `auspex heal status` says "on".
2. **L2:** add a syntax error to a copy of `equator.lua` in the repo, commit, apply, wait. Expected: a heal run starts (journal), the agent fixes the file in the repo, commits `heal <fault id>`, applies, the banner goes away, 1 notification, `auspex heal log` shows the fault. Then `auspex undo` and `git revert` of the test commits restore the test state. Record whether `config.reloaded` fired (Open question 1).
3. **L3:** reproduce the incident. From a herdr pane (no `HYPRLAND_INSTANCE_SIGNATURE`), rename `~/.config/hypr/equator.lua` away and back while Hyprland auto-reloads. Expected: the fault is fixed by the `hyprctl reload` cheap remedy, with no agent.
4. **L4:** `systemctl --user kill --signal=KILL herdr-desktop.service` 6 times in 60 s. Expected: `auspex-heal-kick@herdr-desktop.service.service` runs, and the cheap remedy restarts the unit.
5. **L5:** log in to KDE Plasma. Wait for the timer. Expected: no notification, 1 "not Hyprland" line in `heal.log`, `auspex-check-kde-untouched` passes.
6. **L6:** `auspex heal off`, repeat L2. Expected: no heal run. `auspex heal on`.

## 18. Lock-out analysis

| Risk | Guard |
|---|---|
| A heal run breaks apply | It holds `$AUSPEX_STATE/lock` only for the shared `flock -w 60 -s` wait of section 6, and releases it at once after (Open question 6). Apply takes that lock only through the agent's own `auspex apply`. Hooks only kick with `--no-block`. The agent cannot pass `--force` or `--adopt`. |
| A heal loop: fix, break, fix | Cooldown, 2 attempts per 24 h, a daily cap of 6, undo of failed fixes, and no kick from the heal run's own generations. |
| The agent locks out the operator (bad binds, bad lock screen) | Every change is a generation; a failed fix is undone at once; `auspex undo` and the TTY still work. The heal agent cannot edit `~/.config` directly or run sudo. |
| The agent overwrites an operator hand edit | `apply-drift` with kind `hand-edit` is notify-only and starts no agent (section 4.3). The agent starts only when the manifest source paths are clean, so it never commits or reverts operator work (section 7.3). The agent cannot reset, check out or revert. The prompt forbids changing a hand edit. **Verify at build:** whether `auspex apply` refuses or warns when a target differs from the last generation; if it does not, a hand edit in `~/.config` that the probe has not yet seen can still be overwritten by the agent's apply (Open question 3). |
| The agent widens its own power | `Edit`/`Write` are denied on `claude/`, `hooks/`, `bin/`, `lib/`, `agent/`, `.claude/` and the `auspex-heal` units, so it cannot change the code that apply runs or the settings it runs with (section 9.2). `hyprctl` `dispatch`, `keyword` and `eval` are denied. |
| Self-heal floods the screen | At most 1 notification per outcome; given-up faults notify at most once per 24 h; transient faults are silent. |
| The timer runs in Plasma | It exits at once (section 14). |

## 19. Not in this spec

- The fix of `hooks/post-apply.d/10-reload-hyprland` for an apply from a herdr pane (find the instance with `hyprctl instances -j`). Self-heal covers it with the cheap remedy, but the root fix should be its own ticket.
- Writing the apply targets atomically or in dependency order (for example `equator.lua` before `hyprland.lua`). Also its own ticket.
- Self-heal of system-tier faults with sudo. The operator decided against it.
- Faults that no probe can see (a wrong colour, a slow app). The operator still starts `auspex agent` by hand for these.
- A desktop UI for the reports.

## 20. Open questions

1. **`config.reloaded` on a failed config.** The Hyprland stubs list `config.reloaded`, but they do not say whether it fires when the config has an error. If it does not fire, a hand edit that breaks the config is found only by the timer (up to 30 min later), not at once. Nearest alternative that keeps the operator's decision: keep the Lua hook (it still fires for a good reload after a hand fix, and for a partial error where the top of the file loads), and add `config.props_refreshed` if build shows that it fires in the error case. The build worker records the result of live test L2.
2. **Headless means "cannot edit" today.** Operator decision 1 says "the agent starts headless and repairs user-tier files". The current `--headless` mode denies `Edit` and `Write`. This spec keeps `--headless` as it is (the update check must stay read-only) and adds `--heal`: headless (no window, `claude -p`) but with the write profile in 9.2. This is the nearest form of the decision. If the operator wants 1 mode only, the update-check profile must change.
3. **Hand-edit guard.** A hand edit that the probe sees is now notify-only (section 4.3), and the agent starts only on a clean repo (section 7.3). One gap stays: a hand edit in `~/.config` made after the last probe, when the agent then applies for another fault. A hard guard needs `auspex apply` to detect a target that changed since the last generation. If apply does not do this, the build should not add it under this spec (it changes apply for all callers); it should be a separate ticket.
4. **Base branch.** This spec was written on a branch that is behind main. It does not have `config/hypr/equator.lua` and `systemd/user/herdr-desktop.service` (both from PR #11 on main). The spec refers to them as they are on main. The build must start from a branch that has PR #11.
5. **Daily cap value.** 6 agent starts per 24 h is a guess at cost and noise. The operator can change it; it is 1 constant in `lib/heal.sh` (`HEAL_MAX_AGENT_STARTS_PER_DAY`).
6. **Apply lock release (verify at build).** Section 6 waits with `flock -w 60 -s` on `$AUSPEX_STATE/lock`. The run must release that lock at once after the wait, before probes and before the agent. If it holds it, the agent's own `auspex apply` waits on it and fails. Check with a bats test that runs `auspex apply` from the stub agent.
7. **`auspex check --no-display` in "fixed" (verify at build).** Section 10 adds it as a second condition. Measure how long it takes. If it is too slow for each attempt, run only the parts that cover the changed files, and record the choice.
8. **`hyprctl reload` limit (verify at build).** The cheap remedy reloads at most 1 time per fault id per 24 h (section 7.2). The count goes in `faults/<id>.json`. Check that a reload loop cannot come from the timer and the Lua hook together.
9. **`systemctl --user restart` unit list (verify at build).** Section 9.2 allows `restart *`. The build must replace it with 1 allow rule per auspex unit in section 4.2, if the settings matcher supports it. If not, the build records why and keeps the deny list as the guard.
10. **Stale Hyprland instance (verify at build).** `hyprctl instances -j` can list an instance whose socket is gone. A stale instance, or a socket call that fails, counts as "no Hyprland" (section 4.1): no fault, no remedy, no agent.
