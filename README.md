# auspex

auspex manages one Arch Linux desktop from this repo. It writes the user config for Hyprland, waybar, mako, fuzzel, hyprlock, the herdr app and Claude Code, and keeps each write as a generation that you can undo. Root changes are separate numbered system steps that only the operator applies, with sudo.

Hyprland is a 2nd login session beside KDE Plasma. auspex does not change the KDE config, and KDE stays selectable at login.

![The AVGVR login screen](docs/images/login.png)

## The desktop

### herdr home

The herdr app fills workspace 1. It is the home of the desktop. The user unit `herdr-desktop.service` starts it and restarts it if it stops.

- SUPER + Return goes home to herdr from any workspace.
- SUPER + Q closes the focused window, but not herdr. On herdr it shows a hint.
- The herdr app has a Keys view (the `auspex-keys` mod) that lists the same keys as the overlay below.

> Image slot: herdr home on workspace 1. Not taken, because the live herdr panes hold personal text.

### The equator layout

Hyprland uses the `equator` layout from `config/hypr/equator.lua`. It places tiled windows in rows around the middle of the screen:

| Windows | Layout |
|---|---|
| 1 | The window fills the work area. |
| 2 | 2 columns. |
| 3 | 2 on top, 1 full width on the bottom. |
| 4 | 2 on top, 2 on the bottom. |
| 5 | 3 on top, 2 on the bottom. |
| 6 | 3 on top, 3 on the bottom. |

![The equator layout with 2 windows](docs/images/equator-2.png)

> Image slot: `docs/images/equator-3.png`, the equator layout with 3 windows. Not taken yet.
>
> 3 windows: 2 windows side by side on the top row, and 1 full-width window on the bottom row.

> Image slot: `docs/images/equator-4.png`, the equator layout with 4 windows. Not taken yet.
>
> 4 windows: 2 windows side by side on the top row, and 2 windows side by side on the bottom row.

### waybar

waybar is an inscription band between 2 dentil rails. It shows Roman numeral workspaces on the left, the date and clock in the middle, and `[ VOL ]`, `[ ETH ]` and the tray on the right.

![waybar](docs/images/waybar.png)

### Launcher

SUPER + Space opens fuzzel to start an app.

![fuzzel launcher](docs/images/launcher.png)

## Keys

SUPER + / shows all keys. The list comes from the `-- key:` labels in `config/hypr/hyprland.lua`. `auspex keys render` writes it to `~/.config/hypr/keys.txt`.

![The keys overlay](docs/images/keys-overlay.png)

| Key | Action |
|---|---|
| SUPER + Return | Go home to herdr |
| SUPER + / | Show all keys |
| SUPER + Space | Open an app (launcher) |
| SUPER + Q | Close the window (not herdr) |
| SUPER + F | Make the window fullscreen |
| SUPER + V | Float or tile the window |
| SUPER + Arrows, SUPER + H J K L | Focus the window in that direction |
| SUPER + SHIFT + Arrows, SUPER + SHIFT + H J K L | Swap the window in that direction |
| SUPER + Left drag | Move the window with the mouse |
| SUPER + Right drag | Resize the window with the mouse |
| SUPER + 1..9 | Go to workspace 1 to 9 |
| SUPER + SHIFT + 1..9 | Move the window to workspace 1 to 9 |
| Print | Take a screenshot of an area to edit |
| SHIFT + Print | Copy a screenshot of an area |
| SUPER + Escape | Lock the screen |
| SUPER + SHIFT + E | Exit Hyprland |
| SUPER + ALT + A | Open a Claude agent window |
| Media keys | Volume, mute, play, brightness |

## The AVGVR theme

AVGVR is a Roman theme: dark purple and stone, gold lines, a red crest. One palette file, `themes/avgvr/colors.toml`, drives every target. The fonts are Marcellus SC, Jost and JetBrains Mono.

The theme covers 4 stages:

1. Boot: a plymouth splash.
2. Login: an SDDM theme (the image at the top of this file).
3. Desktop: Hyprland, waybar, mako, fuzzel and the herdr app.
4. Lock: hyprlock, made to look like the login screen.

> Image slot: the lock screen. Not taken, because a live hyprlock locks the session.

To change a color, edit `colors.toml`, then run:

```sh
auspex theme build
auspex apply
```

## Self-heal

auspex finds desktop faults and fixes the ones it safely can.

- Fault classes: a bad Hyprland config, a failed user unit, apply drift, and a pending system step. Apply drift and system steps only send a notification, except when a target file is missing.
- Triggers: after `auspex apply` or `auspex undo`, a Hyprland config reload, a systemd `OnFailure`, and a timer (5 min after boot, then every 30 min). Only 1 heal run happens at a time.
- A fault must stay after a short wait and a cheap fix, such as `hyprctl reload`, before the heal agent starts.
- The heal agent edits only user-tier files. It commits as `heal <fault id>`, never pushes and never uses sudo. If its fix fails, auspex undoes and reverts it.
- A lock, a cooldown and a maximum number of attempts stop loops.
- Each outcome sends 1 mako notification. Reports go to `~/.local/state/auspex/heal/`.
- On KDE a heal run does nothing.

```sh
auspex heal status       # last result
auspex heal log          # recent runs
auspex heal off          # turn self-heal off; "auspex heal on" turns it back on
AUSPEX_HEAL=0 auspex apply   # skip self-heal for 1 command
```

## Install

1. Clone the repo and link the command:

   ```sh
   ln -s "$PWD/bin/auspex" ~/.local/bin/auspex
   ```

2. Apply the system steps in number order. Only the operator does this, at a terminal, with sudo:

   ```sh
   auspex system plan                 # list pending steps
   auspex system apply 010-hyprland-packages
   auspex system undo 010-hyprland-packages   # undo 1 step
   ```

   The steps are in `system/steps/`: Hyprland packages, NVIDIA early KMS, auspex tools, snapper for home, AVGVR fonts, the SDDM theme, the plymouth theme and the boot splash.

3. Apply the user tier:

   ```sh
   auspex plan              # show what apply would change
   auspex apply             # write the targets as a new generation
   auspex undo              # undo the last generation
   auspex undo --to 12      # undo each generation after 12
   auspex status            # commit, last generation, pending steps, drift
   ```

   If a target changed outside auspex, `apply` stops. Use `auspex apply --adopt <target>` to take the live file into the repo, or `--force` to write over it.

## Where things live

| Path | What it holds |
|---|---|
| `bin/` | The `auspex` command and 1 script for each subcommand |
| `lib/` | Shared shell code |
| `manifest/` | The list of targets that `auspex apply` writes |
| `config/` | Source config: Hyprland (`config/hypr/`), waybar, the herdr app, KDE agent shortcuts |
| `templates/` | Templates that the palette fills: hypr, waybar, mako, fuzzel, herdr app, Claude, SDDM, plymouth |
| `themes/avgvr/` | The palette, the SDDM and plymouth themes and the generated theme assets |
| `design/` | The AVGVR design directions |
| `system/steps/` | Root changes, 1 script for each step |
| `systemd/` | User units: herdr desktop, heal, the update timer |
| `migrations/` | One-time changes that run after apply |
| `agent/` | The auspex skill and the heal prompt |
| `tests/` | bats tests |
| `docs/` | Specs and these images |
| `~/.local/state/auspex/` | Generations, the lock, migration markers, system step records, heal reports |

## Check

```sh
bats tests/
bin/auspex check
```

`bin/auspex check` runs every `bin/auspex-check-<name>`. Run 1 check with its name, for example `auspex check heal`.
