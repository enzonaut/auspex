# Review: what makes Omarchy an agentic OS, and what auspex misses

Date: 2026-12-04.

Sources and revisions:

- Omarchy: https://github.com/omacom/omarchy, branch `quattro`, commit `2898423976d596c49128a8038b9e8131fa60964e` (2026-12-05T00:04:08+01:00, `v4.6.0-rc1-468-g289842397`). Cited below as `omarchy@2898423:<path>`. The files were read. No script from the clone was run.
- auspex: commit `57e9f6674d429d129b92c42d6c8550928e0f3727` (2026-12-04). Cited below as `auspex@57e9f66:<path>`.
- The earlier inventory `auspex@57e9f66:docs/research/omarchy-ai-first.md` used Omarchy commit `8807715c71210071487c92afca594ba569219709` (2026-11-25). 553 commits lie between that commit and `2898423`.

## Answer

The operator's belief is correct in part. auspex misses 1 large idea, and it is not a missing file.

In Omarchy the agent is the normal way to use and change the whole desktop. Each function of the OS is a named command that explains itself (700 commands). One skill tells the agent which command or file answers a plain sentence such as "connect my headphones" or "make me a theme". The agent can also make new things (a theme, a plugin, an app) and look at a screenshot of its result.

In auspex the agent is the keeper of the config repo. It has 34 commands, and all of them manage the repo (plan, apply, undo, check, heal). It has no command to do an everyday desktop action, no way to make a new thing, and no way to see the screen.

auspex is ahead of Omarchy on safety: undo for each change, enforced permission levels, drift detection and self-heal. Omarchy runs agents with no permission prompts and gives rollback as advice only.

The big key: make each desktop function a self-describing command, and give the agent a map from the operator's sentences to those commands. auspex has the frame for this (a router, a command lint, a skill) and does not have the content.

## How Omarchy is agentic today

Omarchy states the idea in its own words. The README calls it "a beautiful, fun & agentic Linux distribution" (`omarchy@2898423:README.md:3`). The site says "The malleable OS for the age of agents", "Omarchy gives it the tools and skills to help you understand, fix, and shape the whole system", and quotes the author: "When you can vibe code whatever app comes to your mind, you should be able to vibe code your operating system." (https://omarchy.org/). The author also says that agents in the defaults will "truly democratize Linux" (https://itsfoss.com/news/omarchy-ai-agent-focus/).

The ticket question: what can an agent do on Omarchy that it cannot do on plain Arch with Claude Code installed? The answer has 5 parts.

### K1. Each OS function is a command that the agent can find and call

- `bin/` holds 700 `omarchy-*` executables. 51 of them are `omarchy-agent*` (`omarchy@2898423:bin/`).
- One `omarchy` router dispatches to them as `omarchy <group> <action>`. "There is no registry to maintain. Every executable `bin/omarchy-*` file is a command, and its filename is its default route." (`omarchy@2898423:docs/cli-router.md`).
- Each command has metadata headers. `omarchy commands`, `omarchy <group> --help` and `omarchy commands --json` list them. `omarchy commands --check` is a lint that the tests run (`omarchy@2898423:docs/cli-router.md`).
- The same commands back the menu, the keys and the agent. "The CLI has access to all the internal tooling that is used both via the menu and otherwise." "This is particularly helpful when you're having an AI agent work with you on customization or configuration." (`omarchy@2898423:manual/14-omarchy-cli.md`).
- The commands cover desktop actions, not only config: network, bluetooth, theme, default apps, packages, capture, refresh, snapshot, models (`omarchy@2898423:default/agents/skills/omarchy/SKILL.md`, the list of 26 command groups).

On plain Arch the agent must find the right tool and syntax for each action. On Omarchy the agent reads 1 list.

### K2. One skill maps the user's sentences to commands and files

- `omarchy@2898423:default/agents/skills/omarchy/SKILL.md` (333 lines) is marked "REQUIRED for end-user customization of an Omarchy desktop, and when editing ANY file in ~/.config/".
- It has a "Decision Framework" of 9 steps (line 274) and "Example Requests" that map about 28 plain sentences to a command or a file (line 306).
- It has 7 topic guides: hyprland, shell, theming, apps, system, hooks, capture.
- It gives the safe edit pattern: read, back up, edit, apply, validate with `hyprctl reload` and `hyprctl configerrors`.
- It gives the reset path: `omarchy refresh <app>`, `omarchy refresh config <file>`, `omarchy reinstall configs`.
- It separates the 2 places. The agent never changes `/usr/share/omarchy/` (line 41) and changes only `~/.config/`.
- `omarchy-agent-skills-link` links the skills into each agent harness: `~/.agents/skills`, `~/.claude/skills`, `~/.codex/skills`, `~/.pi/agent/skills`, `~/.gemini/config/skills`, `~/.hermes/skills` (`omarchy@2898423:bin/omarchy-agent-skills-link`). One shared instruction file is `~/.agents/AGENTS.md` (`omarchy@2898423:default/agents/skills/omarchy/system.md:88-91`).
- The repo `AGENTS.md` (193 lines) is for contributors, not for the end user. `CLAUDE.md` is 1 line that points to it (`omarchy@2898423:AGENTS.md`, `omarchy@2898423:CLAUDE.md`).

### K3. The agent runs with no permission prompts

- "Agents launched from the keybinding or menu run unattended" (`omarchy@2898423:bin/omarchy-agent:159`). Examples: `claude --permission-mode auto` (line 197), `agy --dangerously-skip-permissions` (line 175), `codex --approve-for-me` (lines 221-225), `amp --dangerously-allow-all` (line 325).
- The manual says agents "run unattended in their respective don't-stop-to-ask modes" and "treat these skills as experimental... be ready to rollback changes or even invoking `omarchy reinstall configs`" (`omarchy@2898423:manual/17-ai.md`).
- Privilege: `sudo` with a terminal, `pkexec` without one. The agent gives the password dialog a reason, so the user sees which agent asks and why (`omarchy@2898423:default/agents/skills/omarchy/SKILL.md`, release notes v4.6.0-rc1 at https://github.com/omacom/omarchy/releases).
- `omarchy-pkg-add-curated` installs curated apps with no password (`omarchy@2898423:default/agents/skills/omarchy/SKILL.md`, `omarchy@2898423:docs/passwordless-sudo.md`).
- The safety is advice and recovery tools. Nothing enforces a limit on the agent.

### K4. The agent makes new things and sees its result

- Skills: `omarchy-make-theme`, `omarchy-make-plugin`, `omarchy-make-app`, `omarchy-make-game`, `omarchy-diagnose-crash`, `omarchy-contribute` (`omarchy@2898423:default/agents/skills/`).
- `omarchy-agent-make` starts the agent with a fixed prompt for a theme, plugin, app or game (`omarchy@2898423:bin/omarchy-agent-make`).
- `omarchy-agent-look-app|page|plugin|theme` render offscreen and take a screenshot. The skills tell the agent to "look at the window after every change" (`omarchy@2898423:default/agents/skills/omarchy-make-app/SKILL.md:86-94`, `omarchy-make-game/SKILL.md:76-91`, `omarchy-make-plugin/SKILL.md:117-121`).
- The site: "Describe what you want, try what it builds, and share it with everyone." (https://omarchy.org/).

### K5. The agent is always 1 action away

- Keys: `SUPER + SHIFT + CTRL + A` starts the default agent, `SUPER + CTRL + X` opens the agents panel (`omarchy@2898423:default/hypr/bindings/utilities.lua:118,126`).
- A Quake console that starts with the agent picker (`omarchy@2898423:default/hypr/bindings/tiling.lua:34`, `default/hypr/qconsole.lua:17-28`).
- Dictation on `ALT + SPACE` or hold Right Alt (`omarchy@2898423:default/hypr/bindings/dictation.lua:34`, `default/agents/skills/omarchy/system.md`).
- Shell aliases (`omarchy@2898423:default/bash/aliases:48-52`).
- A crash notification that sends the agent to the crash (`omarchy@2898423:bin/omarchy-crash-watch`, `bin/omarchy-agent-crash`, https://omarchy.org/).
- Agent sessions resume after a reboot (`omarchy@2898423:bin/omarchy-agent-resume`).
- First boot invites the user to set a default agent (https://omarchy.org/).
- 22 agent CLIs can be installed, with no forced default. Local models run at `http://127.0.0.1:11435/v1` (`omarchy@2898423:manual/17-ai.md`). `omarchy models use best <text|image|video|music>` picks a model that fits the machine (`omarchy@2898423:default/agents/skills/omarchy/system.md:88-91`).

### What Omarchy does not do

- The agent has no part in update, migration or snapshot. An update takes a snapshot, and `omarchy-snapshot restore` reverses it (`omarchy@2898423:docs/update-process.md`, `manual/30-updates.md`, `manual/47-system-snapshots.md`). The 428 migrations are plain scripts (`omarchy@2898423:migrations/`).
- No scheduled or background agent run was found. The only automatic trigger into an agent is the crash notification, and the user must click it.
- No undo of 1 agent change. The recovery is a config reset or a full snapshot restore.

## What changed since 2026-11-25

All 18 items of the inventory (AI-1 to AI-18) are still present at `2898423`. Release notes: https://github.com/omacom/omarchy/releases (v4.6.0-rc1 on 27 Nov, rc2 on 01 Dec, rc3 on 02 Dec).

### Changed

| Item | Change | Evidence |
|---|---|---|
| AI-1, AI-2 default agent and keys | The key is now `SUPER + SHIFT + CTRL + A`. The default agent is the starred row in the agents panel. Antigravity (`agy`) is added. | `omarchy@2898423:default/hypr/bindings/utilities.lua:118`, `bin/omarchy-install-ai-cli-agy`, release notes rc1 |
| AI-8 agents panel | 1 list for subscriptions, pay-as-you-go and local models. Opens on `SUPER + CTRL + X`. | `omarchy@2898423:default/hypr/bindings/utilities.lua:126`, release notes rc3, commits `ea5838709`, `62e0d5ed5`, `63ec59696` |
| AI-10 crash diagnosis | Out-of-memory kills now also notify. | commit `7f81f1b6b` (2026-11-27) |
| AI-11 local models | A catalog model that fits the machine runs "in a locked-down container with no network". A RAM check comes first. `omarchy models use best`. | release notes rc3, commits `96cd52e36`, `38a148313` |
| AI-12 dictation | Hex is the local engine. Hold Right Alt to speak. | release notes rc1, `omarchy@2898423:default/agents/skills/omarchy/system.md` |
| AI-16 Claude extension in Chromium | Installs when the user signs in to Claude, with no password. | commit `2b2ef0a78` (2026-11-30), `omarchy@2898423:bin/omarchy-agent-account-add:137-141`, `bin/omarchy-install-chromium-claude` |
| AI-17 herdr integration | The herdr server does not start at login. The Herdr app is in Install > AI. | commit `0c67de009` (2026-11-26), release notes rc1 |
| AI-18 first-boot setup | The invitation shows when the machine is online. | release notes rc1 |

### New

| Code | New item | Evidence |
|---|---|---|
| C1 | Agent sessions resume after a reboot, with an option for each login. | `omarchy@2898423:bin/omarchy-agent-resume`, commits `8f191d827` (2026-11-27), `149315c3e` (2026-12-02) |
| C2 | The password dialog shows which agent asks and why. | commit `d4779d424` (2026-11-26), release notes rc1 |
| C3 | New command groups: `omarchy network`, `omarchy bluetooth`, `omarchy rollcall` (hardware check), `omarchy system stats memory`. | release notes rc1, commit `38a148313` |
| C4 | The look tools and make skills work with local models. | commit `d461b9261` (2026-11-27) |
| C5 | Agent notifications. | commits `a900c1f70`, `b06379149` (2026-12-02) |
| C6 | Game Vibes Studio and arcade. | commits `2200cf5e7`, `e169d6e77`, release notes rc3 |
| C7 | Agent CLIs install as packages, not as mise tools. | release notes rc1 |
| C8 | A second Claude or Codex account. | release notes rc3, `omarchy agent account` in `omarchy@2898423:default/agents/skills/omarchy/system.md:88-91` |

### Removed

- Stale agent launchers (commit `4fc6c73b7`, 2026-11-30).
- Plymouth and SDDM helper commands (`omarchy-plymouth-*`, `omarchy-refresh-sddm`, `omarchy-system-sddm-recover`). These are not agent items.

### Missed by the inventory

These existed before 2026-11-25 and the inventory does not list them. They are the center of the idea.

- M1. The command surface as the agent interface (K1). The inventory lists files and does not say that the 700 commands are the main thing the agent uses.
- M2. `omarchy agent make` and the make skills (K4).
- M3. `omarchy agent look` and the screenshot feedback loop (K4).
- M4. The request map in the skill: "Decision Framework" and "Example Requests" (K2).

## What auspex has built

Each item of `auspex@57e9f66:docs/design/ai-first.md`, as built.

| Item | State | Evidence (`auspex@57e9f66:`) |
|---|---|---|
| T1 auspex skill | Built | `agent/skills/auspex/SKILL.md` (100 lines), 9 files in `agent/skills/auspex/reference/`. The scope is change through the repo. |
| T2 agent hotkey and dropdown console | Partly built | `config/agent-keys.conf` (`SUPER+ALT+A`), `config/hypr/agent-binds.lua`, `config/kde/agent-shortcuts.ini`, `config/applications/auspex-agent.desktop`. The dropdown was removed by the operator: `agent/skills/auspex/reference/kde.md:52`. |
| T3 crash handoff | Not built | No match for `coredump` in `bin lib config hooks systemd`. |
| T4 theme colors in Claude Code | Built | `templates/claude/avgvr.json.tpl`, `claude/deny.json:131`. |
| T5 `auspex agent` command | Built | `bin/auspex-agent` (modes `--here`, `--window`, `--headless`, `--heal`). The agent prompts outside the allow list. |
| T6 screen text to clipboard | Not built | No match for `tesseract` or `ocr`. |
| T7 dictation | Not built | Operator decision Q4: no voice input now. |
| T8 one instruction file in the repo | Not built | No tracked `CLAUDE.md` or `AGENTS.md`. |
| N1 safe apply and undo | Built | `bin/auspex-apply`, `bin/auspex-undo`, `bin/auspex-plan`, `bin/auspex-status`, `agent/skills/auspex/reference/apply-undo.md`. |
| N2 permission levels | Built | `claude/deny.json`, `claude/agent-settings.json`, `claude/headless-settings.json`, `claude/heal-settings.json`, `agent/skills/auspex/reference/permissions.md`. |
| N3 machine facts | Built | `bin/auspex-facts` (`--json`, `--logs`, `--section`). |
| N4 scheduled and hotkey runs of skills | Partly built | `bin/auspex-update-check`, `systemd/user/auspex-update-check.service`, `systemd/user/auspex-update-check.timer`. No hotkey run of a skill. |
| N5 game doctor | Not built | Only `bin/auspex-check-hyprland-rules` matches `proton`. |
| N6 fleet on the desktop | Partly built | `bin/auspex-legio`, `config/waybar/config.jsonc:6,17` show the counter. No worker notification and no fleet jump key were found. |
| N7 show the agent a part of the screen | Not built | `config/hypr/hyprland.lua:108,110` capture for the human only. |
| N8 drift check | Built | `bin/auspex-plan`, `bin/auspex-status`, `lib/heal.sh:88` (`probe_apply_drift`). |

Beyond the design, auspex built self-heal: `bin/auspex-heal`, `lib/heal.sh` (4 probes, a cooldown of 1800 s at line 11, a cap of 2 agent attempts per day at line 10), `agent/heal-prompt.md`, the units `auspex-heal.service` and `auspex-heal.timer`, and `docs/specs/self-heal.md`. Omarchy has no equal.

Three facts decide the comparison.

- F1. auspex has the same router pattern as Omarchy. `bin/auspex` dispatches to `bin/auspex-*`, and `bin/auspex-commands` reads metadata headers and has a `--check` lint. It has no `--json` output. The frame of K1 exists.
- F2. The frame holds 34 commands, and each one manages the repo: `agent`, `apply`, `check`, `commands`, `facts`, `heal`, `keys render`, `legio`, `migrate`, `plan`, `status`, `system`, `theme build`, `undo`, `update check` (`agent/skills/auspex/reference/commands.md`). No command does a desktop action. Omarchy has 700 commands in 26 groups.
- F3. The skill covers 1 flow: edit the repo, commit, plan, apply. Rule 2 is "Change files in `~/repos/auspex`, never the target" (`agent/skills/auspex/SKILL.md:18`). The nearest thing to Omarchy's request map is the folder table in `agent/skills/auspex/reference/hyprland.md`. The allow list of the agent gives read access to the live system and write access to the repo only (`claude/agent-settings.json`).

The differences below are operator decisions, not misses (`ai_docs/plans/omarchy-research/decisions.md` in the main checkout, 2026-11-25): the agent always stops for sudo (Q1), scheduled runs only read and report (Q2), no voice input (Q4), no dropdown console.

## Gaps

| Code | Gap | Omarchy or other project | auspex | Operator loses | Cost |
|---|---|---|---|---|---|
| G1 | Desktop functions as commands, with a sentence map | 700 self-describing commands in 26 groups, the same ones behind menu, keys and agent. A skill maps about 28 sentences to them (K1, K2). | 34 repo-management commands. The skill covers the repo edit flow only (F2, F3). | Each everyday request ("connect my headphones", "switch the audio output", "what uses my RAM") makes the agent work from zero, with a permission prompt for each raw command. The answer is slow and differs from run to run. | L for the full set. M for the first 10 to 15 actions and the map. |
| G2 | Make a thing and see the result | `agent make` and `agent look` for theme, plugin, app, game (K4). | None. | The agent cannot check a visual change. The operator must look and report each time. | M |
| G3 | Agent sees the screen on request | `omarchy-agent-look-*` screenshots, capture guide in the skill. | N7 not built. Capture keys are for the human only. | "What is wrong with this window" needs a manual screenshot and a file path. | S |
| G4 | Crash to agent | A crash or OOM notification opens the agent on the crash. | T3 not built. Self-heal covers config faults and failed units, not app crashes. | An app crash gets no automatic diagnosis. | S to M |
| G5 | Entry points | Agent key, Quake console, agents panel, dictation, resume after reboot, first-boot invite (K5). | 1 key, the herdr app, the fleet counter, the update notification. | Fewer ways to reach the agent. Dropdown and voice are refused by decision. The open part is N6: no notification when a worker needs the operator, no jump key. | S for N6 |
| G6 | Command list for machines | `omarchy commands --json`, examples in help. | `auspex commands` has `--markdown` and `--check` only. | A small loss today. It grows with G1. | S |
| G7 | One instruction file | `~/.agents/AGENTS.md` shared by each agent. | T8 not built. | An agent that starts in the repo without the skill has no rules. | S |
| G8 | Game doctor | Not in Omarchy. From the auspex design (N5). | Not built. | Game faults stay manual work. | M |
| G9 | Why-record that the operator can ask | AgntOS stores the user's prompt with each apply in `audit.jsonl` and can undo 1 change (https://github.com/HasNate618/AgntOS). | Part: `auspex apply --reason` and numbered generations. No command to ask "why did this change". | A small loss. The data exists and the question has no command. | S |
| G10 | Agent memory of the user, per-project OS sandbox | KORA OS claims both (https://itsfoss.com/news/kora-ai-desktop-os-unveiled/). | None. Decision OQ1 refuses the Claude Code sandbox. | Not clear. Neither Omarchy nor auspex has it. | L |

Where auspex is ahead of Omarchy: undo of each change (N1), enforced permission levels (N2), drift detection (N8), machine facts in 1 command (N3), scheduled read-only runs (N4), self-heal with caps and commits. A web review of Omarchy raises the rollback concern that auspex already answers (https://itsfoss.com/news/omarchy-ai-agent-focus/).

G1 is the big key. G2 to G7 are smaller and most of them depend on G1 or sit beside it. G8 to G10 do not come from Omarchy.

## Recommended changes

In order of value.

- A1. Add desktop action commands to the `auspex` router (audio, network, bluetooth, display, windows, capture, processes), and add a request map to the skill that links plain sentences to those commands and to the repo files. This closes G1, which is the 1 idea that makes Omarchy agentic and that auspex does not have.
- A2. Add a look command that gives the agent a screenshot of a window, a region or the result of an apply, and put it at the agent level (N7). The agent can then check its own visual work, which also opens the way to G2.
- A3. Send an app crash to the agent through a notification with an Open action (T3). The self-heal design already has the notification and prompt-file parts, so the cost is low.
- A4. Finish N6: a notification when a fleet worker needs the operator, and a jump key. The operator runs build work through the fleet, and a blocked worker stays unseen today.
- A5. Add `auspex commands --json` and an examples header, and add the 1 instruction file (T8). Both are small, and A1 needs the first one to stay correct as the command set grows.

Do not copy Omarchy's unattended mode. The operator decisions Q1 and Q2 refuse it, and the undo and permission model is where auspex is ahead. A1 fits that model: put read-only action commands on the allow list and keep a prompt for the others.

## Not verified

- V1. The final v4.6.0 release notes. Only the first 100000 characters of https://github.com/omacom/omarchy/releases were read, and they include rc1, rc2 and rc3.
- V2. Runtime behavior of each Omarchy command. No script was run. Each statement about behavior comes from the source text, the manual or the release notes.
- V3. The Omarchy `version` file says `4.0.0.alpha` while the tags say `v4.6.0`. The cause was not examined.
- V4. Where the Omarchy menu calls `agent make`. `omarchy@2898423:default/omarchy/omarchy-menu.jsonc:35` has an `// Agent` comment with no entries below it.
- V5. The author's own blog post on the agentic change. It was not found. The author's words come from https://omarchy.org/ and from the It's FOSS report of an X post (https://x.com/dhh/status/2087538364580835804), which was not opened.
- V6. These secondary articles appeared in search results and were not opened: https://frankdasilva.substack.com/p/the-malleable-machine, https://www.capturetheflag.today/malleable-vs-immutable-omarchy-4-bluefin-desktop-agents/, https://www.smfclearinghouse.com/blog/2026-09-25-omarchy-agent-desktop-hermes-daemon/, https://www.starryhope.com/linux/omarchy-plugin-coding-agent/.
- V7. KORA OS is not shipped. Each KORA statement is a company claim from 1 news report. Shadowfetch Linux ("Mission Control", https://itsfoss.com/ai-focused-linux-distros/) was seen in a search result only and is not used in the gaps.
- V8. AgntOS was read from its README only. The code was not read.
- V9. "No scheduled or background agent run" in Omarchy is from a text search of the clone, not from a full read of the 700 commands.
- V10. The unmerged Omarchy branches (`active-agents-panel`, `add-triage-skill`, `add-secure-boot-skill`, `agent-awake`, `agent-default-local`) show direction only. Their content was not read.
- V11. The live behavior of auspex. The code and docs were read. No auspex command was run on the machine.
- V12. Each "not built" mark for auspex comes from a text search of `bin lib config hooks systemd agent` at `57e9f66`. Work in other fleet branches was not examined.
- V13. The count of 28 example requests and of 26 command groups in the Omarchy skill are approximate counts by hand.
- V14. The cost marks S, M and L are estimates from the size of similar auspex files. No design was made.
