# Diagnosis: Battle.net window moves, move keys, mouse drag

Hyprland 0.57.2, Lua config. Date: 2026-12-04.

## Live state at diagnosis

- `hyprctl clients -j` showed no Battle.net window. The open windows were discord, steam (title `Steam`, tiled) and herdr-app, all tiled on workspace 1. Thus no live dispatch on Battle.net was possible. No other window was changed.
- `hyprctl binds -j` showed these live binds:
  - SUPER + SHIFT (modmask 65) + Left, Right, Up, Down, H, J, K, L: dispatcher `swap`.
  - SUPER (modmask 64) + `mouse:272`, mouse bind: dispatcher `drag`.
  - SUPER + `mouse:273`, mouse bind: dispatcher `resize`.

## Cause 1: the Battle.net main window floats

- Evidence: `config/hypr/hyprland.lua` had 1 class rule for `^battle\.net\.exe$`: `float = true, center = true, size = { 1400, 900 }`. No later rule tiled the main window.
- Steam, Lutris and Heroic each have a 2nd rule that tiles the main window by title (for example `class = "^steam$", title = "^Steam$"`, `tile = true`). Battle.net did not have this rule.
- Result: the main window always floated. The tiled move keys (cause 2) did nothing on it.
- Fix: add `class = "^battle\\.net\\.exe$", title = "^Battle\\.net$"`, `tile = true` after the class rule. The last matching rule wins. The login and updater rule (`Battle.net Login`, `Blizzard Battle.net`) stays after it, so those windows still float and center.

## Cause 2: SUPER + SHIFT + direction only swaps

- Evidence: the bind was `hl.dsp.window.swap({ direction = dir })` for each direction key. `hyprctl binds -j` showed dispatcher `swap` on all 8 keys.
- `swap` exchanges 2 tiled windows. A floating window has no tiled neighbour, so the keys did not move any floating window: Battle.net, the Steam dialogs, the Lutris and Heroic dialogs, and the file pickers.
- API check (0.57.2): the binary error text is `hl.window.move: unrecognized arguments. Expected one of: direction, x+y(+relative), workspace, into_group, out_of_group`. Thus a move by pixels is `hl.dsp.window.move({ x = dx, y = dy, relative = true })`. `hyprctl repl` built this dispatcher without error (`HL.Dispatcher(move)`). `HL.Window` has a `floating` field (stubs, `hl.meta.lua`), and `hl.get_active_window().floating` returned `false` for the tiled herdr-app.
- Fix: the bind is a Lua function. When the active window floats, it dispatches `move` by a fixed step of 100 px in that direction. Else it dispatches `swap` as before.

## Cause 3 (not a fault): SUPER + Left drag

- Evidence: the bind `SUPER + mouse:272` runs `hl.dsp.window.drag()` with `{ mouse = true }`, and `hyprctl binds -j` shows it live. Hyprland drags floating windows directly.
- For tiled windows in `lua:equator`, the binary has `CLuaTiledAlgorithm::movedTarget`, `::swapTargets` and `::moveTargetInDirection`. Thus the Lua layout provider gets the drag end and the swap from the generic layout code. `equator.lua` only computes boxes and needs no change.
- No fix in `hyprland.lua` is needed for the drag.
- Mouse drag not verified live: no Battle.net window was open, and the worker cannot do a real pointer drag.

## Wine title bar (step 6b)

- Battle.net runs under Wine on XWayland and draws its own title bar. A drag on that title bar without SUPER was not tested, because no Battle.net window was open.
- If that drag fails, it is a Wine limit: Wine handles the client title bar, not Hyprland. The way to move the window is SUPER + Left drag, which Hyprland handles for every window. The checklist states this.

## Operator test (3 lines)

1. Open Battle.net from Lutris. Hold SUPER and Left drag the main window, the login window, and 1 tiled window on workspace 1. Each must move.
2. Focus the login window (it floats). Press SUPER + SHIFT + Left: it moves 100 px left. Focus a tiled window and press it: it swaps.
3. Run `hyprctl clients -j` and check that the `Battle.net` main window shows `"floating": false`.
