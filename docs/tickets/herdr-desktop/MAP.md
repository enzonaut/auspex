# Map: herdr-desktop

Spec: `docs/specs/herdr-desktop.md`. Decisions: `ai_docs/plans/herdr-desktop/decisions.md` (each ticket copies the decisions it needs). The operator approved the spec on 2026-12-03.

Rules for all tickets:

- No ticket runs `auspex apply`, `auspex undo`, `auspex system prepare`, `auspex system apply` or sudo. The orchestrator applies after merge. Each system step is in the "Operator steps" section of its ticket.
- No test starts a real `herdr-app`, `sddm-greeter`, `fuzzel` or `notify-send`, runs `hyprctl dispatch` or `systemctl --user`, or makes a herdr space. Tests read the repo files or use fakes, as `tests/agent.bats` does.
- No change to KDE files or to game config. Every ticket has `config/kde/`, `~/.local/share/Steam/`, `~/.config/lutris/` and `~/.config/heroic/` in Do not touch. `auspex check kde-untouched` passes after each ticket.
- No new package. No new resident process: `fuzzel` and `notify-send` are one-shot. The desktop unit is never enabled and has no `[Install]`.
- The SDDM theme source is `themes/avgvr/sddm/Main.qml`. Only `bin/auspex theme build` writes `system/files/avgvr/`, `system/files/avgvr/SHA256SUMS` and `themes/avgvr/generated/INPUTS.sha256`. No ticket edits these by hand.
- The SDDM clock format is `"h:mm AP"` (the clock task). Keep it.
- Each label text (`-- key: <KEYS> | <TEXT>`) uses Simplified Technical English and is at most 40 characters.
- Do not send project code, secrets or environment values to any host.
- The run check is `bin/auspex check --no-display`. Each ticket also has its own bats Check.

Ticket 05 comes from the operator addendum `ai_docs/plans/herdr-desktop/layout-addendum.md` (the `equator` tiling layout).

Tickets 01 to 06 form 1 chain, because they share `manifest/user.tsv`, `config/hypr/hyprland.lua`, `tests/hyprland.bats`, `bin/auspex-keys` and `tests/keys.bats`. Tickets 02 to 05 all edit `config/hypr/hyprland.lua`. Ticket 07 shares no file with them and can run beside them. Ticket 08 writes the skill page and the live-test checklist, so it waits for 06 and 07.

| Ticket | Depends |
|---|---|
| [01-desktop-unit](01-desktop-unit.md) | - |
| [02-hyprland-home](02-hyprland-home.md) | 01-desktop-unit |
| [03-workspace-one](03-workspace-one.md) | 02-hyprland-home |
| [04-keys-list](04-keys-list.md) | 03-workspace-one |
| [05-equator-layout](05-equator-layout.md) | 04-keys-list |
| [06-herdr-keys-mod](06-herdr-keys-mod.md) | 05-equator-layout |
| [07-sddm-default-session](07-sddm-default-session.md) | - |
| [08-skill-and-checklist](08-skill-and-checklist.md) | 06-herdr-keys-mod, 07-sddm-default-session |
