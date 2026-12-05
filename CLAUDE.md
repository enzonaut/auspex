# auspex

This repo is auspex. It holds the desktop of this machine: Hyprland (main) and KDE Plasma (fallback).

## Start here

- Run `auspex commands --json` for every command, with its arguments, effect and examples.
- Read `agent/skills/auspex/SKILL.md` before a desktop change.
- Read `agent/skills/auspex/reference/requests.md` for an everyday action.

## Everyday actions

- Sound, network, Bluetooth, monitors, windows, processes and screenshots use
  `auspex audio|net|bt|display|window|proc|look`.
- Read commands run with no prompt.
- Change commands ask first.

## Changes

- Change files in this repo, never the deployed target.
- Run `auspex apply` to deploy a change.
- `auspex undo` reverses the last apply.
- Agents never run sudo.
- For a system step, run `auspex system prepare`.

## Tests

- `bats tests/` runs the test suite.
- `auspex check` runs every repo and desktop check.

## Layout

- `bin/` holds the commands and `lib/` holds their shared code.
- `config/` holds the deployed config files, and `manifest/` maps each file to its target.
- `agent/skills/auspex/` holds the skill and its reference files.
- `docs/specs/` holds the specs.
