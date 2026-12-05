## What changes

- Battle.net follows the Steam rule form. All `battle.net.exe` windows float and center. A new rule tiles the main window, which has the title `Battle.net`. The login and updater windows still float, because their rule comes after the tile rule.
- SUPER + SHIFT + Arrows or HJKL is now float-aware. A floating window moves 100 px in that direction. A tiled window swaps as before. The key label is now "Move floating or swap tiled window". `auspex keys render` wrote this label to `config/hypr/keys.txt` and `config/herdr-app/mods/auspex-keys/keys-data.js`.
- SUPER + Left drag is unchanged. It already moves floating windows and tiled windows in the equator layout.
- The gaming checklist rows for Battle.net now state the tile and float split, the drag, the move keys and the Wine title bar limit.
- New bats tests check the rule order, the Battle.net rule check output and the float-aware move bind.

## Why

- Battle.net's main window always floated, because no title rule tiled it. So it did not act like Steam, Lutris or Heroic.
- The move keys only dispatched `swap`. A floating window has no tiled neighbour, so the keys did nothing on Battle.net, on launcher dialogs or on file pickers.

## Gotchas

- No live test was possible: Battle.net was not open. The 100 px move, the main window tile and the mouse drag are not verified live. `ai_docs/plans/battlenet-move/diagnosis.md` has a 3-line operator test.
- Battle.net draws its own title bar under Wine. A drag on that title bar without SUPER can fail. That is a Wine limit. Use SUPER + Left drag.
- The spec table in `docs/specs/auspex-foundation.md` section 9.5 has no row for the new main window tile rule. Also, `bin/auspex-check-hyprland-rules` does not check that rule. The bats test checks it.
- A move by pixels in Hyprland 0.57 Lua is `hl.dsp.window.move({ x, y, relative = true })`. The key label limit is 40 characters.
