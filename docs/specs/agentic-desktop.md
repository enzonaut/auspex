# Spec: everyday desktop actions for the agent

- Status: draft for build
- Ticket: ai_docs/plans/agentic-desktop/spec-ticket.md
- Source: docs/research/agentic-os-review.md (gap G1, recommendations A1 to A5)
- Model for form: docs/specs/self-heal.md
- Notes: ai_docs/plans/agentic-desktop/spec-notes.md (what the writer examined and did not verify)
- Machine facts date: 2026-12-05

## 0. Terms

- **Desktop command**: a new `bin/auspex-<group>-<action>` file from this spec. It does 1 everyday action on the running desktop. It does not change a repo file or a manifest target.
- **Read command**: a command that only reads state. Header `# auspex:effect=read`.
- **Change command**: a command that changes state (a file, a device, a window or a setting). Header `# auspex:effect=change`.
- **Prompt command**: a change command with the header `# auspex:prompt=true`. Claude Code asks the operator before it runs (an `ask` rule).
- **Tool**: the program that a desktop command calls, for example `wpctl` or `hyprctl`.
- **Tool seam**: the environment variable `AUSPEX_<TOOL>` that names the tool. The default is the bare tool name on `PATH`. Tests set it.
- **Live instance**: the newest Hyprland instance from `hyprctl instances -j` whose pid is in `/proc` (the logic of `heal_hypr_instance` in `lib/heal.sh`).
- **Selector**: the text that names 1 window. See 6.7.
- **Look file**: a PNG that `auspex look` writes for the agent.
- **Request map**: `agent/skills/auspex/reference/requests.md`. It maps plain sentences to a command or a repo file.

## 1. Requirements summary

| ID | Requirement | Section |
|---|---|---|
| R1 | `auspex commands --json` gives name, command, file, group, summary, args, level, sudo, effect, prompt and 1 or more examples for each command | 4 |
| R2 | Every command file has an `auspex:effect` header and 1 or more `auspex:example` headers; `auspex commands --check` fails without them | 4.1 |
| R3 | 15 desktop commands exist in the existing router form, each 1 file | 6 |
| R4 | Each desktop command has plain-text output and `--json` output | 5.3, 6 |
| R5 | Each desktop command uses the exit codes of 5.2 | 5.2 |
| R6 | A missing tool gives exit 3 and names the Arch package | 5.2, 5.4 |
| R7 | A Hyprland-only command exits 4 on KDE Plasma or with no live instance, with a clear message | 5.5 |
| R8 | Read commands have an exact allow rule; change commands have an `ask` rule and no allow rule | 7 |
| R9 | `auspex check permissions` enforces R8 | 7.3 |
| R10 | The request map has 25 or more sentences; a test checks each answer | 8 |
| R11 | `auspex look` writes a PNG of the screen, the active window or a named window, and prints the path | 9 |
| R12 | Look files live in 1 folder with mode 0700, and each run deletes old files | 9.3 |
| R13 | A root `CLAUDE.md` of 60 lines or fewer points a new agent to the commands; a test keeps it short and correct | 10 |
| R14 | No new package, no resident process, no sudo, no KDE change | 3, 11 |
| R15 | Every desktop command has bats tests with stub tools and a temp `HOME` | 13 |

**Accept (whole spec):** `auspex check` passes. `bats tests/` passes. `auspex commands --check` passes. `auspex check permissions` passes. `auspex check skill` passes.

## 2. Parts and file ownership

The build has 5 parts. Each part is 1 ticket or more. The parts own disjoint files. A shared file has 1 owner per step in the order of section 12.

| Part | Name | Owns (creates or changes) |
|---|---|---|
| P1 | A5a: command metadata and `--json` | `bin/auspex-commands`; the header block (the comment lines only) of every existing `bin/auspex-*` file; `lib/common.sh` (new function `auspex_header_all` only); `tests/commands.bats`; `tests/fixtures/commands/` (new); `agent/skills/auspex/reference/commands.md` (regenerated) |
| P2 | A1: desktop commands | `lib/desktop.sh` (new); `bin/auspex-audio-list`, `bin/auspex-audio-output`, `bin/auspex-audio-volume`, `bin/auspex-audio-mute`, `bin/auspex-net-state`, `bin/auspex-net-wifi`, `bin/auspex-bt-list`, `bin/auspex-bt-connect`, `bin/auspex-bt-disconnect`, `bin/auspex-display-list`, `bin/auspex-window-list`, `bin/auspex-window-focus`, `bin/auspex-window-move`, `bin/auspex-proc-top` (all new); `tests/desktop-*.bats` (new); `tests/fixtures/desktop/` (new) |
| P3 | A1: permissions | `claude/agent-settings.json`; `bin/auspex-check-permissions`; `tests/check-permissions.bats` (new); `agent/skills/auspex/reference/permissions.md` |
| P4 | A1: request map and skill | `agent/skills/auspex/reference/requests.md` (new); `agent/skills/auspex/SKILL.md`; `tests/requests.bats` (new) |
| P5 | A2: look | `bin/auspex-look` (new); `tests/look.bats` (new); `tests/fixtures/look/` (new) |
| P6 | A5b: root agent file | `CLAUDE.md` (new, repo root); `tests/agent-file.bats` (new) |

P2 can split into 1 ticket per group (audio, net, bt, display and window, proc). The first P2 ticket creates `lib/desktop.sh`. Later P2 tickets only add functions to it, in their own section of the file, or the orchestrator orders them.

`manifest/user.tsv` has no change. The `bin/` files are not in the manifest. The row `agent/skills/auspex/  ~/.claude/skills/auspex/  tree  any` already deploys the new file `requests.md`.

## 3. Machine facts (2026-12-05)

All facts come from read-only commands on the machine. Section "Not verified" in `spec-notes.md` lists the facts that the writer did not check.

| Fact | Value | Source |
|---|---|---|
| OS | Arch Linux, kernel 7.3.4-arch1-1 | `uname -r` |
| Main session | Hyprland 0.57.2, Lua config | `hyprctl version`, `pacman -Q hyprland` |
| Fallback session | KDE Plasma | `auspex facts` |
| Audio | PipeWire with WirePlumber; `wpctl` (package wireplumber), `pw-dump` (package pipewire) | `pacman -Qo` |
| Audio sinks | 5 nodes with `media.class` = `Audio/Sink` | `pw-dump` |
| Default sink | metadata object `default`, key `default.audio.sink`, value `{"name": "<node.name>"}` | `pw-dump` |
| Volume text | `wpctl get-volume @DEFAULT_AUDIO_SINK@` prints `Volume: 0.20` (with ` [MUTED]` when muted) | `wpctl` |
| Network | NetworkManager 1.58.1, `nmcli` (package networkmanager) | `pacman -Q` |
| Bluetooth | bluez-utils 5.88, `bluetoothctl`; `devices Paired` and `devices Connected` work | `bluetoothctl` |
| Window JSON | `hyprctl -j activewindow` keys include `address`, `at`, `size`, `class`, `title`, `workspace`, `pid`, `floating`, `fullscreen`, `monitor`, `focusHistoryID` | `hyprctl` |
| Monitor JSON | `hyprctl -j monitors all` keys include `name`, `description`, `width`, `height`, `refreshRate`, `scale`, `x`, `y`, `activeWorkspace`, `focused`, `vrr`, `dpmsStatus`, `disabled`, `availableModes` | `hyprctl` |
| hyprctl | has `dispatch <dispatcher> [args]`, `eval <lua>`, `instances`, `-i <sig>`, `-j` | `hyprctl --help` |
| Capture | `grim` (options `-s -g -t -o -T -c`), `slurp`, `satty`, `wl-copy` | `grim -h`, `packages/hyprland.list` |
| Processes | procps-ng 4.0.7; `/proc` | `pacman -Q procps-ng` |
| JSON | `jq` (installed by system step `030-auspex-tools`) | `system/` |
| Runtime folder | `XDG_RUNTIME_DIR=/run/user/1000` in a herdr pane | env |
| Hyprland env in a herdr pane | `HYPRLAND_INSTANCE_SIGNATURE` is not set | env |
| Packages list | `packages/hyprland.list` has wireplumber, grim, slurp, satty, wl-clipboard; it does not list networkmanager or bluez-utils (they are installed) | file |

**No new package.** Every tool is installed now. Section 5.4 names the package of each tool for the exit 3 message.

## 4. Part P1 (A5a): command metadata and `auspex commands --json`

### 4.1 New header lines

Every `bin/auspex-*` file gets these lines in its top comment block, after `# auspex:requires-sudo=`:

```
# auspex:effect=read|change
# auspex:example=<a full command line that starts with "auspex ">
# auspex:example=<another example>          (optional, repeatable)
# auspex:prompt=true                        (optional; only with effect=change)
```

Rules:

- `effect` is required. The value is `read` or `change`.
- `example` is required 1 time or more. Each value starts with `auspex <words of this command>`.
- `prompt` is optional. The only value is `true`. It is allowed only when `effect=change`.

`auspex_header` returns only the first match. Add a new function to `lib/common.sh`:

```
auspex_header_all <file> <key>   # prints every value of the key, 1 per line, in file order
```

It uses the same scan as `auspex_header`: skip the shebang, stop at the first line that is not a comment.

### 4.2 Values for the existing commands

The P1 ticket adds `effect` and 1 example or more to each of the 35 existing files. The values:

| effect | Commands |
|---|---|
| read | `commands`, `facts`, `legio`, `plan`, `status`, `check`, every `check-*` except `check-skill`, `system-plan` |
| change | `agent`, `apply`, `check-skill` (it has `--fix`), `heal`, `keys`, `migrate`, `system-apply`, `system-prepare`, `system-undo`, `theme-build`, `undo`, `update-check` |

No existing command gets `prompt=true`.

**Verify at build:** the P1 builder reads each file and confirms its effect. Where a command has a read mode and a change mode, the value is `change`.

### 4.3 `--check` changes

Add `effect` and `example` to the required headers in `bin/auspex-commands` (the `HEADERS` array, or a second check). `--check` fails when:

- `effect` is missing or not `read` or `change`.
- No `example` line exists.
- An `example` does not start with `auspex <words>` of the same command.
- `prompt` has a value other than `true`, or `prompt=true` is on a `read` command.

### 4.4 `--json` mode

`auspex commands --json` prints 1 JSON array to stdout, sorted by `name`. Each item:

```json
{
  "name": "audio volume",
  "command": "auspex audio volume",
  "file": "bin/auspex-audio-volume",
  "group": "audio",
  "summary": "Set the volume of the default output",
  "args": "<percent>|+<n>|-<n>",
  "level": 2,
  "sudo": false,
  "effect": "change",
  "prompt": true,
  "examples": ["auspex audio volume 40", "auspex audio volume +5"]
}
```

- `name` is the output of `auspex_command_words`.
- `group` is the first word of `name`. For a 1-word command, the group is that word.
- `level` is a number. `sudo` and `prompt` are booleans. `prompt` is `false` when the header is missing.
- The script builds each item with `jq -n --arg ...` and joins the items with `jq -s 'sort_by(.name)'`. It does not build JSON with `printf`.
- When `jq` is missing, `--json` prints `jq is missing; run step 030-auspex-tools` to stderr and exits 3.
- The modes are exclusive. `--json` with another option exits 2.

### 4.5 `--markdown` change

The table gets 1 new column, `Effect`, after `Level`. A prompt command shows `change (prompt)`. `reference/commands.md` is regenerated with `auspex check skill --fix` in each part that adds a command.

**Accept:** the tests in 13.1 pass: the array length equals the count of `bin/auspex-*` files; every item has every key; `auspex commands --check` fails on a fixture command with no `effect`.

## 5. Shared rules for desktop commands (P2, P5)

### 5.1 Form

- 1 file per command: `bin/auspex-<group>-<action>`. `look` is 1 word: `bin/auspex-look`. The existing router `bin/auspex` runs them. Do not add a second router.
- Each file starts with `#!/usr/bin/env bash`, the header block, `set -euo pipefail`, and sources `lib/common.sh` and `lib/desktop.sh`.
- Each file accepts `--json` in any position, and `-h` / `--help` (print usage, exit 0).
- No command starts a resident process, uses sudo, or writes to the repo or to a manifest target.

### 5.2 Exit codes

| Code | Meaning | stderr text |
|---|---|---|
| 0 | OK | none |
| 1 | The tool failed, or the device refused | `<tool> failed: <first line of its stderr>` |
| 2 | Usage error | `usage: auspex <words> <args>` |
| 3 | A tool is not installed | `<tool> is not installed (package <pkg>)` |
| 4 | Hyprland only, and this is not a live Hyprland session | see 5.5 |
| 5 | The selector matched 0 items or more than 1 item | `no match for '<text>'` or `'<text>' matches <n> items:` then 1 line per candidate |

With `--json`, errors still go to stderr as text. stdout is empty on a non-zero exit, except exit 5 with `--json`: stdout is the JSON array of candidates (empty array for no match).

### 5.3 Output

- Plain text: 1 line per item, fields separated by 2 spaces, a header line in capitals. A change command prints 1 line that states the new state, for example `volume 40% (output: Speakers)`.
- `--json`: 1 JSON value. A list command prints an array. A change command prints 1 object with the new state. Each command row in section 6 gives the keys.
- All JSON comes from `jq`. `jq` is a required tool of every desktop command (exit 3 when it is missing).

### 5.4 Tool seams and packages

`lib/desktop.sh` gives:

```
desktop_tool <name>        # prints the path to call: $AUSPEX_<NAME> or <name>; exit 3 with the package if not found
desktop_hypr               # finds the live instance (5.5); prints the signature; exit 4 if none
desktop_hyprctl <args...>  # runs "$(desktop_tool hyprctl)" -i <sig> <args...>
desktop_json_or_text       # small helpers to print the same rows as text or JSON
```

| Tool | Seam | Arch package (for exit 3) |
|---|---|---|
| `wpctl` | `AUSPEX_WPCTL` | wireplumber |
| `pw-dump` | `AUSPEX_PW_DUMP` | pipewire |
| `nmcli` | `AUSPEX_NMCLI` | networkmanager |
| `bluetoothctl` | `AUSPEX_BLUETOOTHCTL` | bluez-utils |
| `hyprctl` | `AUSPEX_HYPRCTL` | hyprland |
| `grim` | `AUSPEX_GRIM` | grim |
| `jq` | `AUSPEX_JQ` | jq |
| `timeout` | none (coreutils, always present) | coreutils |
| `/proc` | `AUSPEX_PROC` (the existing seam of `auspex facts`), `AUSPEX_PROC_AFTER`, `AUSPEX_PROC_INTERVAL` | none |

`desktop_tool` uses `command -v`. A seam value that is not an executable file gives exit 3. Tests use this to test "not installed": set the seam to a path that does not exist.

`desktop_hypr` copies the instance logic of `heal_hypr_instance` (`lib/heal.sh`). It does not source `lib/heal.sh`. Open question 3 asks whether to merge the 2 later.

### 5.5 Session check

A Hyprland-only command calls `desktop_hypr` first.

- If `XDG_CURRENT_DESKTOP` contains `KDE`: exit 4, text `auspex <words> works only on Hyprland; this session is KDE Plasma`.
- Else if no live instance exists: exit 4, text `auspex <words> works only on Hyprland; no running Hyprland instance`.

The check does not use `HYPRLAND_INSTANCE_SIGNATURE`, because a herdr pane does not set it.

Audio, network, Bluetooth and process commands work on both sessions. They make no KDE change.

### 5.6 Time limits

`bluetoothctl` waits forever when `bluetoothd` is not running. Every `bluetoothctl` call runs under `timeout 5` (`timeout 20` for connect and disconnect). The test seam `AUSPEX_BT_TIMEOUT` replaces both values. A timeout gives exit 1 with `bluetoothctl did not answer (is bluetooth.service running?)`.

`nmcli` and `wpctl` calls run under `timeout 5`. A timeout gives exit 1.

## 6. Part P2 (A1): the desktop commands

15 commands: 14 in P2 and `auspex look` in P5 (section 9). 8 read state. 7 change state.

### 6.1 Summary table

| # | Command | Arguments | Effect | Level | Prompt | Tool | Hyprland only |
|---|---|---|---|---|---|---|---|
| 1 | `auspex audio list` | `[--json]` | read | 1 | no | `pw-dump`, `wpctl` | no |
| 2 | `auspex audio output` | `<id>\|<name> [--json]` | change | 2 | yes | `pw-dump`, `wpctl` | no |
| 3 | `auspex audio volume` | `<percent>\|+<n>\|-<n> [--json]` | change | 2 | yes | `wpctl` | no |
| 4 | `auspex audio mute` | `[on\|off\|toggle] [--json]` | change | 2 | yes | `wpctl` | no |
| 5 | `auspex net state` | `[--json]` | read | 1 | no | `nmcli` | no |
| 6 | `auspex net wifi` | `[--json]` | read | 1 | no | `nmcli` | no |
| 7 | `auspex bt list` | `[--json]` | read | 1 | no | `bluetoothctl` | no |
| 8 | `auspex bt connect` | `<mac>\|<name> [--json]` | change | 2 | yes | `bluetoothctl` | no |
| 9 | `auspex bt disconnect` | `<mac>\|<name> [--json]` | change | 2 | yes | `bluetoothctl` | no |
| 10 | `auspex display list` | `[--json]` | read | 1 | no | `hyprctl` | yes |
| 11 | `auspex window list` | `[--json]` | read | 1 | no | `hyprctl` | yes |
| 12 | `auspex window focus` | `<selector> [--json]` | change | 2 | yes | `hyprctl` | yes |
| 13 | `auspex window move` | `<selector> <workspace> [--json]` | change | 2 | yes | `hyprctl` | yes |
| 14 | `auspex proc top` | `[--by ram\|cpu] [--count <n>] [--json]` | read | 1 | no | `/proc` | no |
| 15 | `auspex look` | `[screen\|all\|active\|<selector>] [--json]` | read | 1 | no (open question 1) | `grim`, `hyprctl` | yes |

All commands: exit codes per 5.2. All commands need `jq` (exit 3 when missing). "Not installed" in the rows below means the named tool.

### 6.2 Audio

**1. `auspex audio list`**

- Does: lists the audio outputs (sinks) and marks the default.
- Calls: `pw-dump` once. Selects nodes with `info.props."media.class" == "Audio/Sink"`. Reads the default from the metadata object `default`, key `default.audio.sink`. Then `wpctl get-volume <id>` for each sink.
- Text:
  ```
  ID  DEFAULT  VOLUME  MUTED  NAME
  57  *        20%     no     Speakers (alsa_output.pci-0000_00_1f.3.analog-stereo)
  ```
  `NAME` is `node.description`, then `node.name` in brackets.
- JSON: `[{"id":57,"name":"alsa_output...","description":"Speakers","default":true,"volume":20,"muted":false}]`. `volume` is a whole percent.
- Exit: 0; 1 if `pw-dump` fails; 3 if `pw-dump` or `wpctl` is not installed.
- Not installed: exit 3, `pw-dump is not installed (package pipewire)`.
- Seam: `AUSPEX_PW_DUMP` (fake prints `tests/fixtures/desktop/pw-dump.json`), `AUSPEX_WPCTL` (fake prints `Volume: 0.20` or `Volume: 0.20 [MUTED]` per id).

**2. `auspex audio output <id>|<name>`**

- Does: sets the default output.
- Match: a number is a node id. Other text matches `node.name` exactly, or else a case-insensitive substring of `node.description`. 0 or 2+ matches: exit 5 with the candidates.
- Calls: `pw-dump` (to match), then `wpctl set-default <id>`.
- Text: `default output: Speakers (57)`. JSON: the item of the new default, in the form of row 1.
- Exit: 0; 1 if `wpctl` fails; 2 with no argument; 3; 5.
- Not installed: exit 3, as row 1.
- Seam: as row 1. The test checks `$CALLS/wpctl` holds `set-default 57`.

**3. `auspex audio volume <percent>|+<n>|-<n>`**

- Does: sets the volume of the default output.
- Argument: `40` sets 40%. `+5` and `-5` change by 5 points. The value must be a whole number 0 to 100. Other text: exit 2.
- Calls: `wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 40%` (or `5%+`, `5%-`). Then `wpctl get-volume @DEFAULT_AUDIO_SINK@` to print the new state. `-l 1.0` caps the volume at 100% (open question 7).
- Text: `volume 40%`. JSON: `{"volume":40,"muted":false}`.
- Exit: 0; 1; 2; 3.
- Not installed: exit 3, `wpctl is not installed (package wireplumber)`.
- Seam: `AUSPEX_WPCTL`. The test checks the exact arguments in `$CALLS/wpctl`.

**4. `auspex audio mute [on|off|toggle]`**

- Does: mutes or unmutes the default output. No argument means `toggle`.
- Calls: `wpctl set-mute @DEFAULT_AUDIO_SINK@ 1|0|toggle`, then `wpctl get-volume @DEFAULT_AUDIO_SINK@`.
- Text: `muted` or `not muted`. JSON: `{"volume":20,"muted":true}`.
- Exit: 0; 1; 2 for other text; 3.
- Not installed: as row 3.
- Seam: as row 3.

### 6.3 Network

**5. `auspex net state`**

- Does: shows the network state and each device.
- Calls: `nmcli -t -f STATE,CONNECTIVITY general` and `nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device`. `-t` output escapes `:` as `\:`. The parser splits on unescaped `:` and removes the escape.
- Text:
  ```
  STATE      connected (full)
  DEVICE  TYPE      STATE      CONNECTION
  enp5s0  ethernet  connected  Wired connection 1
  ```
- JSON: `{"state":"connected","connectivity":"full","devices":[{"device":"enp5s0","type":"ethernet","state":"connected","connection":"Wired connection 1"}]}`. An empty connection is `null`.
- Exit: 0; 1 if `nmcli` fails (for example NetworkManager is not running); 3.
- Not installed: exit 3, `nmcli is not installed (package networkmanager)`.
- Seam: `AUSPEX_NMCLI`. The fake prints a fixture per argument list. 1 fixture holds a name with `:` to test the escape.

**6. `auspex net wifi`**

- Does: lists the Wi-Fi networks that NetworkManager knows now. It does not start a scan.
- Calls: `nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no`.
- Text: `IN-USE  SIGNAL  SECURITY  SSID`, sorted by signal, high first. A hidden network shows `(hidden)`.
- JSON: `[{"ssid":"Home","signal":72,"security":"WPA2","in_use":true}]`. A hidden SSID is `null`.
- Exit: 0 (an empty list is 0: the machine can have no Wi-Fi device); 1; 3.
- Not installed: as row 5.
- Seam: as row 5.

### 6.4 Bluetooth

**7. `auspex bt list`**

- Does: lists paired devices and marks the connected ones. It also states if the controller is powered.
- Calls: `bluetoothctl show` (reads `Powered: yes|no`; the text `No default controller available` means no controller), `bluetoothctl devices Paired`, `bluetoothctl devices Connected`. Each line is `Device <MAC> <name>`.
- Text: `POWERED yes`, then `MAC  CONNECTED  NAME`.
- JSON: `{"powered":true,"devices":[{"mac":"AA:BB:CC:DD:EE:FF","name":"Headset","connected":true}]}`.
- Exit: 0; 1 on no controller or a timeout (5.6); 3.
- Not installed: exit 3, `bluetoothctl is not installed (package bluez-utils)`.
- Seam: `AUSPEX_BLUETOOTHCTL`. The fake prints a fixture per first argument pair.

**8. `auspex bt connect <mac>|<name>`**

- Does: connects 1 paired device.
- Match: a MAC (6 hex pairs) matches exactly, case-insensitive. Other text is a case-insensitive substring of the paired names. 0 or 2+ matches: exit 5.
- Calls: `bluetoothctl devices Paired`, then `timeout 20 bluetoothctl connect <MAC>`, then `bluetoothctl info <MAC>` and reads `Connected: yes`. The exit status of `bluetoothctl connect` is not trusted; the `info` result decides.
- Text: `connected Headset (AA:BB:...)`. JSON: the device object of row 7.
- Exit: 0; 1 if `info` does not show `Connected: yes`, or the controller is off (text: `Bluetooth is off`; the command does not power it on); 2; 3; 5.
- Not installed: as row 7.
- Seam: as row 7.

**9. `auspex bt disconnect <mac>|<name>`**

- Does: disconnects 1 device. Match rules as row 8, but against connected devices.
- Calls: `bluetoothctl devices Connected`, `timeout 20 bluetoothctl disconnect <MAC>`, `bluetoothctl info <MAC>` (`Connected: no`).
- Text: `disconnected Headset (AA:BB:...)`. JSON: as row 8.
- Exit: as row 8.
- Not installed: as row 7.
- Seam: as row 7.

### 6.5 Display

**10. `auspex display list`**

- Does: lists the monitors and the active mode of each. Hyprland only.
- Calls: `hyprctl -i <sig> -j monitors all`.
- Text: `NAME  MODE  SCALE  POSITION  FOCUSED  VRR  DESCRIPTION`. `MODE` is `<width>x<height>@<refresh rounded to 2 decimals>`. A disabled monitor shows `MODE` = `disabled`.
- JSON: `[{"name":"DP-1","description":"...","width":5120,"height":2160,"refresh":165.0,"scale":1.0,"x":0,"y":0,"focused":true,"vrr":true,"disabled":false,"dpms":true,"workspace":"1"}]`.
- Exit: 0; 1; 3; 4.
- Not installed: exit 3, `hyprctl is not installed (package hyprland)`.
- Seam: `AUSPEX_HYPRCTL`. The fake answers `instances -j` (with a pid of a live fake process: the test passes `$$`) and `-i <sig> -j monitors all` from fixtures. The KDE test sets `XDG_CURRENT_DESKTOP=KDE`.
- KDE: exit 4. `kscreen-doctor` support is open question 6.

### 6.6 Windows

**11. `auspex window list`**

- Does: lists the mapped windows and marks the focused window. Hyprland only.
- Calls: `hyprctl -j clients`, `hyprctl -j activewindow`, `hyprctl -j monitors all` (to name the monitor of each window).
- Text: `ADDRESS  FOCUSED  WORKSPACE  MONITOR  CLASS  TITLE`. Titles are cut to 60 characters in text, not in JSON.
- JSON: `[{"address":"0x5a1c...","class":"firefox","title":"...","workspace":"2","monitor":"DP-1","focused":false,"floating":false,"fullscreen":0,"pid":1234}]`.
- Exit: 0; 1; 3; 4.
- Not installed: as row 10.
- Seam: as row 10, plus `clients` and `activewindow` fixtures.

**12. `auspex window focus <selector>`**

- Does: focuses 1 window, and switches to its workspace. Hyprland only.
- Calls: resolves the selector (6.7) to 1 address, then `hyprctl -i <sig> dispatch focuswindow address:<address>`.
- Text: `focused firefox: <title> (workspace 2)`. JSON: the window object of row 11.
- Exit: 0; 1 if `dispatch` does not print `ok`; 2; 3; 4; 5.
- Not installed: as row 10.
- Seam: as row 11. The test checks `$CALLS/hyprctl` holds `dispatch focuswindow address:0x...`.

**13. `auspex window move <selector> <workspace>`**

- Does: moves 1 window to a workspace and does not follow it. Hyprland only.
- Argument: `<workspace>` is a whole number 1 or more. Other text: exit 2.
- Calls: resolves the selector, then `hyprctl -i <sig> dispatch movetoworkspacesilent <n>,address:<address>`.
- Text: `moved firefox to workspace 4`. JSON: the window object after the move (read again with `clients`).
- Exit: as row 12.
- Not installed: as row 10.
- Seam: as row 12.

**Verify at build (rows 12, 13):** the writer did not run `dispatch` (it changes state). The builder runs `hyprctl dispatch focuswindow address:<addr>` and `movetoworkspacesilent` 1 time on the live session and confirms the output `ok` with the 0.57 Lua config. If `dispatch` is not available, use `hyprctl eval` with the `hl.dsp` form and record it in the ticket notes (open question 4).

### 6.7 Selector

A selector names 1 window. The command reads `hyprctl -j clients` and keeps the mapped windows.

| Form | Match |
|---|---|
| `address:0x<hex>` | the exact address |
| `class:<text>` | `class` equals the text, case-insensitive |
| `title:<text>` | `title` contains the text, case-insensitive |
| `pid:<n>` | the exact pid |
| `<text>` (no prefix) | `class` equals the text, or else `title` contains the text, case-insensitive |

0 matches or 2+ matches: exit 5. The output lists the candidates in the form of row 11. The command never passes the selector text to `hyprctl`. It passes only the address. So Hyprland regex rules do not apply.

### 6.8 Processes

**14. `auspex proc top [--by ram|cpu] [--count <n>]`**

- Does: lists the processes that use the most RAM or CPU. Default `--by ram`, `--count 10` (1 to 50).
- Reads: `$AUSPEX_PROC` (default `/proc`). For each `<pid>/`: `comm`, `status` (`Uid`, `VmRSS`), `stat` (fields 14 and 15, `utime` and `stime`).
- CPU: reads `stat` 2 times, `AUSPEX_PROC_INTERVAL` seconds apart (default 1). The second read uses `$AUSPEX_PROC_AFTER` (default the same as `AUSPEX_PROC`). CPU % = delta ticks / (`getconf CLK_TCK` × interval) × 100. 100% is 1 full core. The command does not use `ps %cpu`, because that value is the average since the process started.
- RAM: `VmRSS` in MiB. A process with no `VmRSS` (a kernel thread) is skipped.
- User: the name from `getent passwd <uid>`, or the uid if none.
- A process that ends between the reads is skipped.
- Text: `PID  USER  CPU%  RAM_MIB  NAME`.
- JSON: `{"by":"ram","interval":1,"processes":[{"pid":1234,"user":"lordvader","cpu":12.5,"ram_mib":512,"name":"firefox"}]}`.
- Exit: 0; 2 for a bad option.
- Not installed: no external tool (only `/proc`, `getconf`, `getent` from glibc). `jq` is still required.
- Seam: `AUSPEX_PROC` and `AUSPEX_PROC_AFTER` point to 2 fixture trees, `tests/fixtures/desktop/proc-a/` and `proc-b/`. The tests set `AUSPEX_PROC_NOSLEEP=1`: the command uses the interval in the formula but does not sleep.

### 6.9 Usage notes for the skill

- To find a window, the agent runs `auspex window list --json`, then passes `address:<address>` to `window focus` or `window move`.
- To find an output, the agent runs `auspex audio list --json`, then passes the id.

## 7. Part P3 (A1): permissions

### 7.1 Rule

- A read command (level 1): 1 exact allow rule in `claude/agent-settings.json`, in the "auspex words" form. No group-wide rule. `Bash(auspex audio*)` would allow `auspex audio volume` too, because `bin/auspex-check-permissions` and Claude Code treat a `*` rule as a prefix.
- A change command (level 2, `prompt=true`): 1 rule in a new `permissions.ask` array in `claude/agent-settings.json`. No allow rule.
- `claude/deny.json`, `claude/headless-settings.json` and `claude/heal-settings.json` do not change. No desktop command goes on the headless or heal lists (open question 5).

### 7.2 Exact change to `claude/agent-settings.json`

Add these lines to `permissions.allow` (after the existing `auspex` rules):

```json
"Bash(auspex audio list*)",
"Bash(auspex net state*)",
"Bash(auspex net wifi*)",
"Bash(auspex bt list*)",
"Bash(auspex display list*)",
"Bash(auspex window list*)",
"Bash(auspex proc top*)",
"Bash(auspex look*)",
"Read(~/.cache/auspex/look/**)"
```

Add a new key `permissions.ask`:

```json
"ask": [
  "Bash(auspex audio output*)",
  "Bash(auspex audio volume*)",
  "Bash(auspex audio mute*)",
  "Bash(auspex bt connect*)",
  "Bash(auspex bt disconnect*)",
  "Bash(auspex window focus*)",
  "Bash(auspex window move*)"
]
```

`Bash(auspex look*)` and the `Read` rule move to `ask` if open question 1 is decided "prompt". The `Read` rule lets the agent open a look file with no prompt (9.3).

No existing allow rule is a prefix of a new command. The P3 builder confirms this with `auspex check permissions` (7.3 adds the test).

### 7.3 Change to `bin/auspex-check-permissions`

- Read `permissions.ask` of `claude/agent-settings.json` into an array `ask`.
- For a level 1 or 2 command with no `prompt=true`: no change (an allow rule is required).
- For a command with `prompt=true`:
  - Fail if no rule in `ask` matches it (`matches`): `prompt command '<cmd>' has no ask rule in claude/agent-settings.json`.
  - Fail if any rule in `allow` covers it (`allows`): `prompt command '<cmd>' has an allow rule in claude/agent-settings.json`.
  - Fail if any rule in the live `~/.claude/settings.json` allow list covers it (the same rule as level 1 and 2 today).
- For a command with `effect=read`: fail if a rule in `ask` matches it (a read command must not prompt).
- New test file `tests/check-permissions.bats` with fixture repos built by `make_repo_copy`:
  - a prompt command with an ask rule and no allow rule passes;
  - a prompt command covered by `Bash(auspex audio*)` in allow fails;
  - a prompt command with no ask rule fails.

### 7.4 Change to `reference/permissions.md`

- Level 2 row: "The agent, with an undo point, or after the operator says yes at a prompt".
- Add the examples `auspex audio volume`, `auspex window move` to level 2, and `auspex audio list`, `auspex window list` to level 1.
- "Where the rules live": `claude/agent-settings.json` holds the level 1 and 2 allow rules and the `ask` rules of prompt commands.
- "What to do at each level", level 2: "A prompt command: run it. Claude Code asks the operator. It has no undo point; to reverse it, run the opposite command."

### 7.5 Not verified

Claude Code documents `permissions.ask`. The writer did not test the order of `deny`, `ask` and `allow` when 2 rules match. The design does not need the order: a prompt command has no allow rule, and no deny rule covers a desktop command. The P3 builder records the result of 1 manual test in an `auspex agent` session (13.2).

## 8. Part P4 (A1): the request map

### 8.1 File

`agent/skills/auspex/reference/requests.md`:

```markdown
# Requests

Plain requests and the command or file that answers them. Run the command
with `--json` when you need to parse the output.

| Request | Answer |
|---|---|
| What audio outputs do I have? | `auspex audio list` |
| Play sound through my headphones | `auspex audio output` |
...
```

- 1 table, 2 columns. Each Answer cell holds exactly 1 backticked span: an `auspex ...` command, or a repo path (for example `config/hypr/hyprland.lua`).
- 25 rows or more. At least 1 row for each of the 15 desktop commands. At least 5 rows map to a repo file or an existing command (for example "make the gaps smaller" → `config/hypr/hyprland.lua`; "why did my desktop break" → `auspex heal`; "what changed last" → `auspex status`).
- An Answer must not hold `<` or `>` placeholders inside the span. The command words only, with no arguments. The skill text tells the agent where the arguments come from.

Minimum row set (the P4 builder can add more):

| # | Request | Answer |
|---|---|---|
| 1 | What audio outputs do I have? | `auspex audio list` |
| 2 | Play sound through my headphones | `auspex audio output` |
| 3 | Switch the sound to the speakers | `auspex audio output` |
| 4 | Turn the volume down | `auspex audio volume` |
| 5 | Set the volume to 30 percent | `auspex audio volume` |
| 6 | Mute the sound | `auspex audio mute` |
| 7 | Am I online? | `auspex net state` |
| 8 | Which Wi-Fi networks can I see? | `auspex net wifi` |
| 9 | Is my headset connected? | `auspex bt list` |
| 10 | Connect my headphones | `auspex bt connect` |
| 11 | Disconnect the controller | `auspex bt disconnect` |
| 12 | What monitors do I have? | `auspex display list` |
| 13 | What refresh rate is my monitor at? | `auspex display list` |
| 14 | What windows are open? | `auspex window list` |
| 15 | Bring Firefox to the front | `auspex window focus` |
| 16 | Move Discord to workspace 3 | `auspex window move` |
| 17 | What is using all my RAM? | `auspex proc top` |
| 18 | Why is my CPU busy? | `auspex proc top` |
| 19 | Look at my screen | `auspex look` |
| 20 | What does this window show? | `auspex look` |
| 21 | What is this machine? | `auspex facts` |
| 22 | What did auspex change last? | `auspex status` |
| 23 | Undo the last desktop change | `auspex undo` |
| 24 | Is the desktop healthy? | `auspex heal` |
| 25 | Make the gaps smaller | `config/hypr/hyprland.lua` |
| 26 | Add a hotkey | `auspex keys` |
| 27 | What commands does auspex have? | `auspex commands` |

**Verify at build:** the P4 builder confirms that `auspex heal` and `auspex keys` are the right answers for rows 24 and 26 by reading their summaries in `auspex commands --json`.

### 8.2 Test `tests/requests.bats`

- Counts the table rows (lines that start with `| ` after the separator line). Fails if fewer than 25.
- For each row: extracts the Answer span. Fails if there is not exactly 1 span.
- An `auspex ...` span: the words after `auspex` must equal a `name` in `auspex commands --json`. The test reads the JSON with `jq -r '.[].name'`.
- Any other span: the path must exist in the repo.
- Each desktop command `name` (group in `audio net bt display window proc look`) must appear in 1 row or more.

`auspex check skill` already checks that each backticked `auspex` span routes, and that each repo path exists. The new test adds the exact name match, the count and the coverage.

### 8.3 Change to `SKILL.md`

- Add `requests.md` to the Reference table: "Plain requests mapped to a command or a repo file. Read it first for an everyday desktop action."
- Add a section "Desktop actions" of 8 lines or fewer:
  - For an everyday action (sound, network, Bluetooth, monitors, windows, processes, a screenshot), use the `auspex` desktop commands. They do not change repo files.
  - Read commands run with no prompt. Change commands ask the operator.
  - Use `--json` to parse output. Pass a window `address:` from `auspex window list --json`.
  - A command that exits 4 works only on Hyprland. On KDE, say so. Do not try another tool.
- `SKILL.md` stays at 150 lines or fewer (`auspex check skill`).

## 9. Part P5 (A2): `auspex look`

### 9.1 Row

**15. `auspex look [screen|all|active|<selector>]`**

- Does: writes a PNG of the screen, all screens, the active window, or 1 named window. Prints the path. The agent then opens the path with its Read tool. Hyprland only.
- Target (default `screen`):
  - `screen`: the focused monitor. `grim -o <monitor name>`.
  - `all`: every enabled monitor in 1 image. `grim` with no `-o`.
  - `active`: the focused window. Geometry from `hyprctl -j activewindow` (`at`, `size`). `grim -g "<x>,<y> <w>x<h>"`.
  - `<selector>`: 1 window, per 6.7. The window must be on the active workspace of a monitor. If it is not, exit 5 with `window '<text>' is not visible (workspace <n>)`. The command does not switch workspaces.
- A region capture shows what is on the screen in that region. A window on top of the target is in the image. The text output says `region capture`.
- Size: `grim -s <factor>`. The factor keeps the long side of the image at 2048 px or less. Factor = min(monitor `scale`, 2048 / long side of the logical size). For a window, the logical size is `size`. For a monitor, it is `width` / `scale` by `height` / `scale`.
- Calls: `hyprctl -j monitors all`, `hyprctl -j activewindow` or `clients`, then `grim`.
- Text: 1 line, the absolute path. JSON: `{"path":"/home/.../look-20261205T101500Z-1.png","target":"screen","monitor":"DP-1","width":2048,"height":864,"region":false}`. `width` and `height` are the computed values.
- Exit: 0; 1 if `grim` fails or writes no file; 2; 3; 4; 5.
- Not installed: exit 3, `grim is not installed (package grim)`, or as row 10 for `hyprctl`.
- Seam: `AUSPEX_HYPRCTL` (fixtures as rows 10 and 11), `AUSPEX_GRIM` (the fake writes the 8-byte PNG signature to its last argument and logs its arguments), `AUSPEX_LOOK_DIR` (a folder in `TEST_TMP`).
- Effect: read, level 1. It writes only into its own folder. Permission: open question 1.

### 9.2 Not used

- `grim -T` (capture 1 toplevel, also when it is covered) is in this `grim`. The writer did not test it with Hyprland 0.57. Phase 1 does not use it. A later change can use it for `<selector>` and remove the "visible" rule.
- `slurp` (interactive region) is not used. The agent cannot answer it.

### 9.3 Files and cleanup

- Folder: `$AUSPEX_LOOK_DIR`, default `$HOME/.cache/auspex/look`. The command creates it with mode 0700 and sets 0700 again if the mode is different. The command does not use `XDG_CACHE_HOME`: the `Read` rule in 7.2 names `~/.cache/auspex/look/**`.
- File name: `look-<UTC time %Y%m%dT%H%M%SZ>-<n>.png`. `<n>` starts at 1 and goes up until the name is free. Mode 0600 (`umask 077`).
- Cleanup at the start of each run, before the capture:
  - Delete `look-*.png` files older than 15 minutes (`find -mmin +15`).
  - Then keep only the 20 newest `look-*.png` files.
  - Do not delete any other file. Do not follow links.
- No timer and no resident process does cleanup. The files are also under `~/.cache`, which the operator can clear at any time.
- The output path is absolute. The agent must not copy a look file into the repo.

**Accept:** the test makes 25 old files and 3 new files with `touch -d`, runs `auspex look`, and checks that only the newest 20 remain, and none older than 15 minutes.

## 10. Part P6 (A5b): root agent file

### 10.1 File

`CLAUDE.md` in the repo root (open question 2: `CLAUDE.md` or `AGENTS.md`). Claude Code loads it when it starts in the repo with no skill. Fleet workers in this repo also load it. So it must be short and must not give orders that conflict with a worker's ticket.

Outline (60 lines or fewer):

1. Title and 1 line: "This repo is auspex. It holds the desktop of this machine: Hyprland (main) and KDE Plasma (fallback)."
2. "Start here" (3 lines): run `auspex commands --json` for every command; read `agent/skills/auspex/SKILL.md` before a desktop change; read `agent/skills/auspex/reference/requests.md` for an everyday action.
3. "Everyday actions" (4 lines): sound, network, Bluetooth, monitors, windows, processes and screenshots use `auspex audio|net|bt|display|window|proc|look`. Read commands run with no prompt; change commands ask.
4. "Changes" (5 lines): change files in this repo, never the deployed target; run `auspex apply` to deploy; `auspex undo` reverses; never run sudo; for a system step run `auspex system prepare`.
5. "Tests" (2 lines): `bats tests/` and `auspex check`.
6. "Layout" (5 lines or fewer): `bin/`, `lib/`, `config/`, `manifest/`, `agent/skills/auspex/`, `docs/specs/`.

The file names only commands and paths that exist. It does not repeat the command list.

### 10.2 Test `tests/agent-file.bats`

- `CLAUDE.md` exists and has 60 lines or fewer.
- Each backticked `auspex ...` span: its words, without `--` options and without `|` alternatives, must equal a `name` in `auspex commands --json`, or a group name of 1 or more commands. The test expands `auspex audio|net|bt` into 1 group per word.
- Each backticked repo path exists.
- The file does not contain the words `sudo` outside the sentence "never run sudo" (a simple grep check).

## 11. Constraints check

| Constraint | How the spec meets it |
|---|---|
| No new resident process | Every command runs and exits. Look cleanup runs inside `auspex look`. |
| No sudo | No command calls sudo, pkexec or run0. `bluetoothctl` and `nmcli` run as the user. |
| No new package | Every tool is installed now (section 3). |
| No KDE change | No command writes KDE files. Hyprland-only commands exit 4 on KDE. |
| 1 router | The existing `bin/auspex` routes every new file. |
| Test seams | Section 5.4 and each row. |

Note: `networkmanager` and `bluez-utils` are installed but are not in `packages/hyprland.list`. This spec does not add them. A missing tool gives exit 3 with the package name.

## 12. Shared files and the order of changes

| Order | Part | Shared file and change |
|---|---|---|
| 1 | P1 | `lib/common.sh`: add `auspex_header_all`. Every existing `bin/auspex-*`: add `effect` and `example`. `bin/auspex-commands`: `--json`, `--check`, `--markdown` Effect column. Regenerate `agent/skills/auspex/reference/commands.md`. |
| 2 | P2 | New `bin/auspex-*` files with all headers. Regenerate `commands.md`. Until P3 lands, `auspex check permissions` fails for the new commands. So P2 and P3 merge together, or P3 lands first with the rules (a rule for a missing command is harmless). Recommended: P3 before P2. |
| 2a | P3 | `claude/agent-settings.json`: allow and ask lines of 7.2. `bin/auspex-check-permissions`: 7.3. `reference/permissions.md`: 7.4. |
| 3 | P5 | `bin/auspex-look` (its permission lines are already in 2a). Regenerate `commands.md`. |
| 4 | P4 | `reference/requests.md` (needs every desktop command, so after P2 and P5). `SKILL.md`. |
| 5 | P6 | `CLAUDE.md` (needs `requests.md` and `--json`). |

`manifest/user.tsv`: no change, in every part.

`agent/skills/auspex/reference/commands.md` is generated. Each part that adds a command regenerates it with `auspex check skill --fix` and commits the result. 2 parts that run in parallel will conflict on it. The second part to merge regenerates it again.

## 13. Tests

### 13.1 bats

Every test uses `auspex_test_setup` from `tests/test_helper.bash`: temp `HOME`, `AUSPEX_STATE`, `FAKES` first on `PATH`, `CALLS`. Fakes come from `make_fake <name> [body]`. Output fixtures live in `tests/fixtures/desktop/` and `tests/fixtures/look/`.

| File | Tests (at least) |
|---|---|
| `tests/commands.bats` (P1) | `--json` is a valid array; its length equals the count of `bin/auspex-*`; every item has the 11 keys; `effect` is `read` or `change`; `examples` is not empty; `--check` fails on a fixture command with no `effect`, with no `example`, with an example of another command, and with `prompt=true` on a read command; `--json` without `jq` exits 3; `--json --markdown` exits 2. |
| `tests/desktop-audio.bats` | rows 1 to 4: text and JSON of `list`; default marked from the metadata; `output 57` calls `wpctl set-default 57`; `output speak` matches by description; an ambiguous name exits 5 and lists candidates; `volume 40`, `+5`, `-5` call the right `wpctl` arguments with `-l 1.0`; `volume 140` and `volume loud` exit 2; `mute` with no argument calls `toggle`; `AUSPEX_WPCTL=/nonexistent` exits 3 and the message names wireplumber. |
| `tests/desktop-net.bats` | rows 5, 6: text and JSON; a connection name with `\:` is unescaped; an empty Wi-Fi list exits 0 with `[]`; `nmcli` exit 8 gives exit 1; not installed gives exit 3 with networkmanager. |
| `tests/desktop-bt.bats` | rows 7 to 9: list with 2 paired and 1 connected; no controller gives exit 1; a fake that sleeps 10 s gives exit 1 within the timeout (the test sets a short timeout through `AUSPEX_BT_TIMEOUT=1`); connect by name calls `connect <MAC>`; `info` with `Connected: no` gives exit 1; a MAC in lower case matches. |
| `tests/desktop-hypr.bats` | rows 10 to 13: monitors text and JSON; KDE gives exit 4 and the message names KDE Plasma; no instance gives exit 4; `instances -j` with a dead pid gives exit 4; `window list` marks the focused window; each selector form; `window focus firefox` calls `dispatch focuswindow address:0x...`; `window move firefox 4` calls `movetoworkspacesilent 4,address:0x...`; `window move firefox x` exits 2; 2 matches exit 5. |
| `tests/desktop-proc.bats` | row 14: `--by ram` sorts by `VmRSS`; `--by cpu` uses `proc-a` and `proc-b` deltas; a pid missing from `proc-b` is skipped; a kernel thread is skipped; `--count 3` gives 3 rows; `--count 0` exits 2. |
| `tests/check-permissions.bats` (P3) | 7.3. |
| `tests/requests.bats` (P4) | 8.2. |
| `tests/look.bats` (P5) | `screen` calls `grim -o DP-1 -s <factor>`; `active` calls `grim -g` with the `activewindow` geometry; a selector on a hidden workspace exits 5; the file mode is 0600 and the folder mode is 0700; cleanup per 9.3; the factor for a 5120×2160 monitor at scale 1 is 0.4; KDE exits 4; `AUSPEX_GRIM=/nonexistent` exits 3. |
| `tests/agent-file.bats` (P6) | 10.2. |

`AUSPEX_BT_TIMEOUT` and `AUSPEX_PROC_NOSLEEP` are test seams only. The skill does not name them.

### 13.2 Live tests (on the machine, by the build worker)

Read commands only, with no prompt needed:

- `auspex audio list`, `auspex net state`, `auspex net wifi`, `auspex bt list`, `auspex display list`, `auspex window list`, `auspex proc top --by cpu`, each with and without `--json`. Each exits 0.
- `auspex look` and `auspex look active`. Open the PNG and confirm it shows the screen. Confirm the folder mode is 0700.

Change commands: the build worker runs each 1 time and reverses it at once, only with a value that is the same as the current state (for example `auspex audio volume <current>`, `auspex window focus` on the focused window). The worker does not connect or disconnect a Bluetooth device. The operator tests `bt connect` and `bt disconnect` later.

Permissions: in an `auspex agent --here` session, `auspex audio list` runs with no prompt and `auspex audio volume <current>` asks.

## 14. Not in this spec

- Wi-Fi connect and disconnect, VPN, airplane mode.
- Bluetooth pair, trust and power on.
- Monitor mode changes (`auspex display set`).
- Brightness and media keys (`brightnessctl`, `playerctl`).
- Kill a process.
- A dropdown console, voice input or unattended mode (the operator decided against them).
- A KDE version of `display`, `window` and `look`.

## 15. Phase 2 (outline only)

### 15.1 A3: crash to agent

When an app or a user unit crashes, auspex gives the agent the crash facts: the unit or process, the last journal lines and the core dump summary. It reuses the self-heal paths (`auspex heal kick`, the report folder) and adds a fault class for app crashes from `coredumpctl`. It only reads and reports, per the operator decision that scheduled runs only read and report. A later spec states the probe, the de-duplication and the text to the agent.

### 15.2 A4: fleet worker needs the operator

When a fleet worker is blocked and waits for the operator, the desktop shows 1 notification (`notify-send` through mako), with the worker name and the reason. 1 key (in `config/agent-keys.conf`) jumps to the herdr pane of that worker. The source of the event is the horch ledger or a herdr hook. A later spec states the event source, the de-duplication, the key and the KDE behavior.

## 16. Open questions

The orchestrator decides each question. Each has a recommendation.

1. **Look permission: allow or prompt?** A screenshot can show private text. But the agent needs it often, and the PNG stays local in a 0700 folder. Recommend: **allow** (level 1, no prompt) for `auspex agent` sessions only; do not add it to the headless or heal lists.
2. **`CLAUDE.md` or `AGENTS.md`?** Claude Code loads `CLAUDE.md` by itself; it does not load `AGENTS.md`. Fleet workers also load a root `CLAUDE.md`. Recommend: **`CLAUDE.md`**, 60 lines or fewer, with no orders that conflict with a worker ticket.
3. **Merge the Hyprland instance helper?** `desktop_hypr` copies `heal_hypr_instance`. Recommend: **copy now; merge into `lib/common.sh` in a later ticket**, so P2 does not change `lib/heal.sh`.
4. **`hyprctl dispatch` or `hyprctl eval` for focus and move?** `dispatch` is in `hyprctl --help` of 0.57.2. Recommend: **`dispatch`**, with the verify-at-build step of 6.6. Use `eval` only if `dispatch` fails live.
5. **Desktop read commands in `headless-settings.json`?** The scheduled runs only read and report, and do not need desktop state. Recommend: **no**.
6. **KDE support for `display list` with `kscreen-doctor -o`?** Recommend: **Hyprland only in Phase 1**; a later ticket adds KDE.
7. **Cap the volume at 100%?** Recommend: **yes** (`wpctl set-volume -l 1.0`). Over 100% can damage hearing and clip.
8. **Look files in `~/.cache/auspex/look` or `$XDG_RUNTIME_DIR/auspex/look`?** The runtime folder is in RAM and is cleared at logout. But a Claude `Read` rule cannot name it without the uid. Recommend: **`~/.cache/auspex/look`**, with the 15-minute and 20-file cleanup.
9. **Order of P2 and P3.** Recommend: **P3 first** (the rules), then P2, so `auspex check permissions` passes at each merge.

## 17. Verify at build

- 4.2: the effect of each existing command.
- 6.6: `hyprctl dispatch focuswindow` and `movetoworkspacesilent` with the 0.57 Lua config.
- 6.6: the keys of `hyprctl -j clients` (`mapped`, `hidden`, `address`, `workspace.name`, `monitor`).
- 6.3: the `nmcli ... device wifi list --rescan no` output on this machine.
- 6.4: the exit status and text of `bluetoothctl connect` when it fails (the spec uses `info` to decide).
- 9.1: the monitor `scale` and the PNG size that `grim -s` gives.
- 7.5: the `ask` prompt in an `auspex agent` session.
- 8.1: rows 24 and 26 of the request map.
