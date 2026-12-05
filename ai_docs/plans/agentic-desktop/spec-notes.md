# Spec notes: agentic desktop commands

These notes go with `docs/specs/agentic-desktop.md`. They list what the writer examined and what the writer did not verify.

## Examined

### Plans and decisions

- `ai_docs/plans/agentic-desktop/spec-ticket.md` (the ticket).
- `ai_docs/plans/agentic-os-review/` (the review that names A1 to A5).
- The project `decisions.md` entries about levels, permissions and the skill.
- `docs/specs/self-heal.md` (the form and the section order of an existing spec).

### Code in the repo

- `bin/auspex` (the router: the longest match of `bin/auspex-<words>`).
- `bin/auspex-commands` (the header parse, `--markdown`, `--check`).
- `bin/auspex-check-permissions` (`matches`, `allows`, the level 1, 2 and 3 rules, the live settings check).
- `bin/auspex-check-skill` (the routes and the span checks).
- `lib/common.sh` (`auspex_header`, `auspex_command_words`, `auspex_manifest_load`).
- `lib/heal.sh` (the helper form that `lib/desktop.sh` copies).
- `claude/deny.json`, `claude/agent-settings.json`, `claude/headless-settings.json`.
- `manifest/user.tsv` (`agent-settings.json` goes to `~/.config/auspex/claude/agent-settings.json`).
- `agent/skills/auspex/SKILL.md` and `agent/skills/auspex/reference/permissions.md`.
- `tests/*.bats` and `tests/fixtures/` (the stub form: a fake tool on `PATH` or an `AUSPEX_<TOOL>` variable).
- `config/hypr/hyprland.lua` and `packages/hyprland.list`.
- The repo root list. There is no root `CLAUDE.md` now.

### Live read-only checks on this machine

- `pacman -Qo` for `hyprctl`, `grim`, `wpctl`, `pw-dump`, `nmcli`, `bluetoothctl`, `timeout`, `jq`.
- `hyprctl version` (Hyprland 0.57.2), `hyprctl -j activewindow`, `hyprctl -j monitors all`.
- `pw-dump` and `wpctl get-volume @DEFAULT_AUDIO_SINK@`.
- `bluetoothctl devices` (bluez 5.88).
- `nmcli --version` (1.58) and `nmcli -t general`.
- `grim -h` (the `-s`, `-o`, `-g` and `-T` options).
- The session environment: `XDG_CURRENT_DESKTOP`, `HYPRLAND_INSTANCE_SIGNATURE`, `XDG_RUNTIME_DIR`.

The writer did not run a command that changes state.

## Not verified

1. `hyprctl dispatch focuswindow address:0x...` and `hyprctl dispatch movetoworkspacesilent <ws>,address:0x...` with the 0.57 Lua config. These change state, so the writer did not run them. Verify at build in a live test.
2. The precedence of the Claude Code `ask` list over the `allow` list when both match. The spec puts change commands only in `ask`, so the result does not depend on it. Verify at build.
3. `grim -T <toplevel>` with Hyprland 0.57. The spec does not use it. It uses `grim -g` with the window geometry.
4. The monitor scale and the PNG size that `grim -s <factor>` gives. The formula is in spec section 9. Verify the long side is 2048 px or less on the live monitor.
5. The `nmcli -t -f ... device wifi list` output on this machine. Wi-Fi may be absent. The fixture form comes from the nmcli manual, not from live output.
6. The wireplumber version. `wpctl --version` fails. The spec uses only `wpctl status`, `get-volume`, `set-volume`, `set-mute` and `set-default`, which exist in all current versions.
7. The keys `mapped` and `hidden` in `hyprctl -j clients` on 0.57. The spec filters on them. Verify at build with a live read.
8. The exit status of `bluetoothctl connect` when the connect fails. The spec does not trust that status. After the connect, it runs `bluetoothctl info <MAC>` and reads `Connected: yes`.
9. The `effect` value the spec gives to each existing command (spec section 4.2). The writer read the summary and the code of each, but did not run each one.
10. Request map rows 24 and 26 (spec section 8). Their wording is a guess at how the operator talks. The operator can change them.
