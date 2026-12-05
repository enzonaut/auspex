#!/usr/bin/env bats

load test_helper

PKG_STEP="$AUSPEX_REPO/system/steps/010-hyprland-packages.sh"
KMS_STEP="$AUSPEX_REPO/system/steps/020-nvidia-early-kms.sh"

setup() {
    auspex_test_setup
    unset HYPRLAND_INSTANCE_SIGNATURE
    export AUSPEX_SYSTEM_STATE="$TEST_TMP/system-state"
    export AUSPEX_MKINITCPIO_DIR="$TEST_TMP/mkinitcpio.conf.d"
    export INSTALLED="$TEST_TMP/installed"
    : >"$INSTALLED"
    make_fake pacman '
case "$1" in
  -Qq) shift; rc=0; for p in "$@"; do grep -qx "$p" "$INSTALLED" || rc=1; done; exit $rc ;;
  -S) shift; for p in "$@"; do [[ $p == -* ]] || grep -qx "$p" "$INSTALLED" || echo "$p" >>"$INSTALLED"; done ;;
  -Rns) shift; for p in "$@"; do [[ $p == -* ]] || sed -i "/^$p\$/d" "$INSTALLED"; done ;;
  *) exit 2 ;;
esac'
    make_fake mkinitcpio
}

teardown() {
    auspex_test_teardown
}

run_step() {
    run bash -c 'source "$1"; "$2"' _ "$1" "$2"
}

hypr_repo_copy() {
    make_repo_copy
    mkdir -p "$AUSPEX/config"
    cp -a "$AUSPEX_REPO/config/hypr" "$AUSPEX_REPO/config/agent-keys.conf" "$AUSPEX/config/"
}

@test "010 installs every package of packages/hyprland.list" {
    run_step "$PKG_STEP" check
    [ "$status" -ne 0 ]
    run_step "$PKG_STEP" apply
    [ "$status" -eq 0 ]
    for p in hyprland hypridle hyprlock xdg-desktop-portal-hyprland hyprpolkitagent waybar mako fuzzel; do
        grep -qx "$p" "$INSTALLED"
    done
    run_step "$PKG_STEP" check
    [ "$status" -eq 0 ]
    run_step "$PKG_STEP" undo
    [ "$status" -eq 0 ]
    [ ! -s "$INSTALLED" ]
}

@test "020 names Omarchy 8807715 and keeps the main mkinitcpio config" {
    grep -q '8807715' "$KMS_STEP"
    run grep -E '/etc/mkinitcpio\.conf([^.]|$)' "$KMS_STEP"
    [ "$status" -eq 1 ]
    [ "$(cat "$AUSPEX_REPO/system/files/auspex-nvidia.conf")" = 'MODULES+=(nvidia nvidia_modeset nvidia_uvm nvidia_drm)' ]
}

@test "020 apply writes the drop-in and rebuilds, undo removes it" {
    run_step "$KMS_STEP" check
    [ "$status" -ne 0 ]
    run_step "$KMS_STEP" apply
    [ "$status" -eq 0 ]
    cmp "$AUSPEX_REPO/system/files/auspex-nvidia.conf" "$AUSPEX_MKINITCPIO_DIR/auspex-nvidia.conf"
    [ "$(fake_calls mkinitcpio)" = "-P" ]
    run_step "$KMS_STEP" check
    [ "$status" -eq 0 ]
    run_step "$KMS_STEP" apply
    [ "$(fake_calls mkinitcpio | wc -l)" -eq 1 ]
    run_step "$KMS_STEP" undo
    [ "$status" -eq 0 ]
    [ ! -e "$AUSPEX_MKINITCPIO_DIR/auspex-nvidia.conf" ]
    [ "$(fake_calls mkinitcpio | wc -l)" -eq 2 ]
}

@test "keys render makes the Hyprland binds from config/agent-keys.conf" {
    run auspex keys render --print
    [ "$status" -eq 0 ]
    [[ "$output" == *'==> config/hypr/agent-binds.lua <=='* ]]
    [[ "$output" == *'hl.bind("SUPER + ALT + A", hl.dsp.exec_cmd("auspex agent --window"))'* ]]
}

@test "the main config holds no agent key and loads agent-binds.lua" {
    run grep -E '^hl\.bind\(.*auspex agent' "$AUSPEX_REPO/config/hypr/hyprland.lua"
    [ "$status" -eq 1 ]
    grep -q 'dofile(config_dir .. "agent-binds.lua")' "$AUSPEX_REPO/config/hypr/hyprland.lua"
}

@test "hypridle locks at 10 min, turns the display off at 15 min, never suspends" {
    f="$AUSPEX_REPO/config/hypr/hypridle.conf"
    grep -qx '    timeout = 600' "$f"
    grep -qx '    timeout = 900' "$f"
    run grep 'systemctl suspend' "$f"
    [ "$status" -eq 1 ]
}

@test "check hyprland-rules passes, and fails when a rule is missing" {
    hypr_repo_copy
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    sed -i '/\^gamescope\$/d' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL gamescope"* ]]
}

@test "check hyprland fails when an env var is missing" {
    hypr_repo_copy
    sed -i '/NVD_BACKEND/d' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL NVD_BACKEND"* ]]
}

@test "check hyprland runs Hyprland --verify-config on the repo config" {
    make_fake Hyprland 'exit 0'
    run auspex check hyprland
    [ "$status" -eq 0 ]
    [ "$(fake_calls Hyprland)" = "--verify-config -c $AUSPEX/config/hypr/hyprland.lua" ]
}

@test "check hyprland prints skip when Hyprland is not installed" {
    if command -v Hyprland >/dev/null 2>&1; then
        skip "Hyprland is installed"
    fi
    run auspex check hyprland
    [ "$status" -eq 77 ]
    [[ "${lines[-1]}" == skip:* ]]
}

@test "the manifest installs the Hyprland and browser flag files, none to KDE config" {
    m="$AUSPEX_REPO/manifest/user.tsv"
    for f in hyprland.lua agent-binds.lua hypridle.conf; do
        grep -qP "^config/hypr/$f\t~/.config/hypr/$f\tcopy\thyprland$" "$m"
    done
    grep -qP '^config/browser-flags/chrome-flags.conf\t~/.config/chrome-flags.conf\tcopy\tany$' "$m"
    grep -qP '^config/browser-flags/brave-flags.conf\t~/.config/brave-flags.conf\tcopy\tany$' "$m"
    [ "$(cat "$AUSPEX_REPO/config/browser-flags/chrome-flags.conf")" = '--password-store=kwallet6' ]
    run auspex check kde-untouched
    [ "$status" -eq 0 ]
}

@test "check kde-untouched passes keys.txt and fails kglobalshortcutsrc and kwinrc" {
    make_repo_copy
    mkdir -p "$AUSPEX/manifest"
    printf '%s\n' \
        $'config/kde/agent-shortcuts.ini\t~/.config/kglobalshortcutsrc\tmerge:kglobalshortcuts\tkde' \
        $'config/applications/auspex-agent.desktop\t~/.local/share/applications/auspex-agent.desktop\tcopy\tkde' \
        $'config/hypr/keys.txt\t~/.config/hypr/keys.txt\tcopy\tany' >"$AUSPEX/manifest/user.tsv"
    run auspex check kde-untouched
    [ "$status" -eq 0 ]
    cp "$AUSPEX/manifest/user.tsv" "$TEST_TMP/base.tsv"
    for tgt in kglobalshortcutsrc kwinrc; do
        cp "$TEST_TMP/base.tsv" "$AUSPEX/manifest/user.tsv"
        printf 'config/x\t~/.config/%s\tcopy\tany\n' "$tgt" >>"$AUSPEX/manifest/user.tsv"
        run auspex check kde-untouched
        [ "$status" -ne 0 ]
        [[ "$output" == *"FAIL manifest line 4: ~/.config/$tgt touches a KDE file ($tgt)"* ]]
    done
}

render_hypr() {
    source "$AUSPEX_REPO/lib/common.sh"
    AUSPEX="$AUSPEX_REPO" auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" \
        "$AUSPEX_REPO/templates/hypr/$1" "$TEST_TMP/$2"
}

@test "theme.lua renders the AVGVR look with no unresolved key" {
    render_hypr theme.lua.tpl theme.lua
    out="$TEST_TMP/theme.lua"
    refute_grep '{{' "$out"
    grep -q 'border_size = 1' "$out"
    grep -q 'rounding = 0' "$out"
    grep -q 'disable_hyprland_logo = true' "$out"
    grep -q 'allow_session_lock_restore = true' "$out"
    grep -q '/ 100' "$out"
}

@test "hyprpaper.conf sets the AVGVR wallpaper for every monitor" {
    cp "$AUSPEX_REPO/templates/hypr/hyprpaper.conf.tpl" "$TEST_TMP/h.conf"
    grep -q '^preload = ~/.local/share/auspex/wallpaper/avgvr.png$' "$TEST_TMP/h.conf"
    grep -q '^wallpaper = , ~/.local/share/auspex/wallpaper/avgvr.png$' "$TEST_TMP/h.conf"
}

@test "hyprpaper is the only new package and starts with Hyprland" {
    grep -qx hyprpaper "$AUSPEX_REPO/packages/hyprland.list"
    grep -q 'hl.exec_cmd("hyprpaper")' "$AUSPEX_REPO/config/hypr/hyprland.lua"
}

@test "the manifest has the 3 theme rows and the deny list covers each target" {
    for t in '.config/hypr/theme.lua	render' '.config/hypr/hyprpaper.conf	render' '.local/share/auspex/wallpaper/avgvr.png	copy'; do
        grep -qF "~/$t	hyprland" "$AUSPEX_REPO/manifest/user.tsv" ||
            grep -P "~/${t%%	*}\t${t##*	}\thyprland" "$AUSPEX_REPO/manifest/user.tsv"
        for tool in Edit Write; do
            grep -qF "$tool(~/${t%%	*})" "$AUSPEX_REPO/claude/deny.json"
        done
    done
}

@test "check theme runs Hyprland --verify-config on the rendered config" {
    make_fake Hyprland 'echo "$HOME $*" >>"$TEST_TMP/hypr.calls"; [ -f "$HOME/.config/hypr/theme.lua" ]'
    run "$AUSPEX_REPO/bin/auspex-check-theme"
    [[ "$output" == *"ok   Hyprland --verify-config passes"* ]]
    grep -q -- '--verify-config -c .*/hyprland.lua' "$TEST_TMP/hypr.calls"
}

hook_body() {
    awk -v start="hl.on(\"$1\", function()" \
        'index($0, start) == 1 { inside = 1; next } inside && /^end\)/ { exit } inside' "$2"
}

bind_body() {
    awk -v start="hl.bind(\"$1\", function()" \
        'index($0, start) == 1 { inside = 1; next } inside && /^end\)/ { exit } inside' "$2"
}

@test "the start hook starts herdr-desktop.service and does not exec herdr-app" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    hook_body hyprland.start "$f" | grep -qF 'systemctl --user start herdr-desktop.service'
    run grep -F '[workspace 1 silent] herdr-app' "$f"
    [ "$status" -eq 1 ]
    run grep -n ghostty "$f"
    [ "$status" -eq 1 ]
}

@test "SUPER+Return goes to workspace 1 and starts herdr-desktop.service, with no jq" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    body="$(bind_body 'SUPER + Return' "$f")"
    grep -qF 'hl.dsp.focus({ workspace = "1" })' <<<"$body"
    grep -qF 'herdr-desktop.service' <<<"$body"
    run grep -w jq "$f"
    [ "$status" -eq 1 ]
}

@test "the shutdown hook and SUPER+SHIFT+E stop herdr-desktop.service" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    hook_body hyprland.shutdown "$f" | grep -qF 'systemctl --user stop herdr-desktop.service'
    bind_body 'SUPER + SHIFT + E' "$f" | grep -qF 'systemctl --user stop herdr-desktop.service'
}

@test "SUPER+Q does not close herdr-app and closes other windows" {
    body="$(bind_body 'SUPER + Q' "$AUSPEX_REPO/config/hypr/hyprland.lua")"
    grep -qF 'w.class == "herdr-app"' <<<"$body"
    grep -qF 'hl.dispatch(hl.dsp.window.close())' <<<"$body"
}

@test "the herdr-app window rule is still present" {
    grep -qF 'hl.window_rule({ match = { class = "^herdr-app$" }, tile = true, workspace = "1" })' \
        "$AUSPEX_REPO/config/hypr/hyprland.lua"
}

@test "check hyprland-rules fails when the layout is a bare Lua layout name" {
    hypr_repo_copy
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   layout lua:equator is registered"* ]]
    sed -i 's/layout = "lua:equator"/layout = "equator"/' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *'FAIL layout "equator": Hyprland gives dwindle'* ]]
}

@test "check hyprland-rules fails when the lua layout is not registered" {
    hypr_repo_copy
    sed -i 's/layout = "lua:equator"/layout = "lua:other"/' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *'FAIL layout lua:other: no hl.layout.register("other")'* ]]
}

@test "check hyprland-rules fails when the start hook does not start the unit" {
    hypr_repo_copy
    sed -i '/systemctl --user start herdr-desktop.service")$/d' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL hyprland.start hook: no systemctl --user start herdr-desktop.service"* ]]
    [[ "$output" == *"ok   hyprland.shutdown hook runs"* ]]
}

@test "check hyprland-rules fails when the herdr-app rule is missing" {
    hypr_repo_copy
    sed -i '/\^herdr-app\$/d' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL herdr app"* ]]
}

@test "workspace 1 has no gaps and no border only while herdr is alone" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF 'hl.workspace_rule({ workspace = "1", persistent = true })' "$f"
    grep -qxF '  workspace = "r[1-1]w[tv1]",' "$f"
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   workspace 1 is persistent"* ]]
    [[ "$output" == *"ok   workspace 1 alone rule sets gaps_in = 0"* ]]
    [[ "$output" == *"ok   workspace 1 alone rule sets gaps_out = 0"* ]]
    [[ "$output" == *"ok   workspace 1 alone rule sets border_size = 0"* ]]
}

@test "check hyprland-rules fails when the workspace 1 alone rule is missing" {
    hypr_repo_copy
    sed -i 's/r\[1-1\]w\[tv1\]/w[tv1]/' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL workspace 1 alone rule (r[1-1]w[tv1]): missing"* ]]
}

@test "check hyprland-rules fails when the workspace 1 alone rule keeps a border" {
    hypr_repo_copy
    sed -i 's/border_size = 0,/border_size = 2,/' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL workspace 1 alone rule: no border_size = 0"* ]]
}

@test "check hyprland-rules fails when workspace 1 has no gaps for every tile count" {
    hypr_repo_copy
    sed -i 's/workspace = "1", persistent = true/workspace = "1", gaps_out = 0, persistent = true/' \
        "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL workspace 1 rule: sets no gaps or no border for every tile count"* ]]
}

@test "no hook moves windows off workspace 1" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    run grep -E 'hl\.on\("window\.(open|move_to_workspace)"|move_off_workspace|workspace = "2"' "$f"
    [ "$status" -eq 1 ]
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   no hook moves windows off workspace 1"* ]]
}

@test "check hyprland-rules fails when a window.open hook comes back" {
    hypr_repo_copy
    printf 'hl.on("window.open", function(w)\nend)\n' >>"$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL window hook: a window.open or window.move_to_workspace hook moves windows"* ]]
}

@test "SUPER + arrows and H J K L focus, SUPER + L is no longer lock" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF '  Left = "left", Right = "right", Up = "up", Down = "down",' "$f"
    grep -qxF '  H = "left", L = "right", K = "up", J = "down",' "$f"
    grep -qxF '  hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = dir }))' "$f"
    run grep -F 'hl.bind("SUPER + L"' "$f"
    [ "$status" -eq 1 ]
}

@test "SUPER + SHIFT + arrows and H J K L move a floating window or swap a tiled window" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF '  hl.bind("SUPER + SHIFT + " .. key, function() move_or_swap(dir) end)' "$f"
    grep -qxF '  if w and w.floating then' "$f"
    grep -qxF '    hl.dispatch(hl.dsp.window.move({ x = step[1], y = step[2], relative = true }))' "$f"
    grep -qxF '    hl.dispatch(hl.dsp.window.swap({ direction = dir }))' "$f"
    grep -qxF '  left = { -100, 0 }, right = { 100, 0 }, up = { 0, -100 }, down = { 0, 100 },' "$f"
}

@test "the Battle.net main window tiles and its other windows float" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    float_line="$(grep -nxF 'hl.window_rule({ match = { class = "^battle\\.net\\.exe$" }, float = true, center = true, size = { 1400, 900 } })' "$f" | cut -d: -f1)"
    tile_line="$(grep -nxF 'hl.window_rule({ match = { class = "^battle\\.net\\.exe$", title = "^Battle\\.net$" }, tile = true })' "$f" | cut -d: -f1)"
    login_line="$(grep -nxF 'hl.window_rule({ match = { title = "^(Battle\\.net Login|Blizzard Battle\\.net)$" }, float = true, center = true })' "$f" | cut -d: -f1)"
    [ -n "$float_line" ] && [ -n "$tile_line" ] && [ -n "$login_line" ]
    [ "$float_line" -lt "$tile_line" ]
    [ "$tile_line" -lt "$login_line" ]
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   Battle.net"* ]]
    [[ "$output" == *"ok   Battle.net login and updater"* ]]
}

@test "SUPER + left drag moves and SUPER + right drag resizes a window" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF 'hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })' "$f"
    grep -qxF 'hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })' "$f"
}

@test "SUPER + Escape locks the screen" {
    grep -qxF 'hl.bind("SUPER + Escape", hl.dsp.exec_cmd("pidof hyprlock || hyprlock"))' \
        "$AUSPEX_REPO/config/hypr/hyprland.lua"
}

@test "the rendered keys.txt lists the focus, swap, mouse and lock keys" {
    run auspex keys render --print
    [ "$status" -eq 0 ]
    [[ "$output" == *"SUPER + Arrows, HJKL    Focus the window in that direction"* ]]
    [[ "$output" == *"SUPER + SHIFT + Arrows, HJKL  Move floating or swap tiled window"* ]]
    [[ "$output" == *"SUPER + Left drag       Move the window with the mouse"* ]]
    [[ "$output" == *"SUPER + Right drag      Resize the window with the mouse"* ]]
    [[ "$output" == *"SUPER + Escape          Lock the screen"* ]]
    [[ "$output" != *"SUPER + L               "* ]]
}

@test "Steam menus float but only titled Steam windows are centered" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF 'hl.window_rule({ match = { class = "^steam$" }, float = true })' "$f"
    grep -qxF 'hl.window_rule({ match = { class = "^steam$", title = "^.+$" }, float = true, center = true })' "$f"
    run grep -E '^hl\.window_rule\(\{ match = \{ class = "\^steam\$" \}.*center' "$f"
    [ "$status" -eq 1 ]
    run auspex check hyprland-rules
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   Steam windows and menus"* ]]
    [[ "$output" == *"ok   Steam titled dialogs"* ]]
}

@test "check hyprland-rules fails when the untitled Steam rule centers" {
    hypr_repo_copy
    sed -i 's/{ class = "^steam\$" }, float = true })/{ class = "^steam$" }, float = true, center = true })/' \
        "$AUSPEX/config/hypr/hyprland.lua"
    grep -qF '{ class = "^steam$" }, float = true, center = true })' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check hyprland-rules
    [ "$status" -eq 1 ]
    [[ "$output" == *"FAIL Steam windows and menus"* ]]
}

@test "SUPER+Space execs fuzzel and no bind is SUPER+D" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qF 'hl.bind("SUPER + Space", hl.dsp.exec_cmd("fuzzel"))' "$f"
    run grep -F 'hl.bind("SUPER + D"' "$f"
    [ "$status" -eq 1 ]
}

@test "hyprland.lua sets the Bibata-Modern-Classic cursor at size 24 in the env" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qxF 'hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")' "$f"
    grep -qxF 'hl.env("XCURSOR_SIZE", "24")' "$f"
    grep -qxF 'hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Classic")' "$f"
    grep -qxF 'hl.env("HYPRCURSOR_SIZE", "24")' "$f"
}

@test "the start hook sets the cursor in gsettings and in Hyprland" {
    body="$(hook_body hyprland.start "$AUSPEX_REPO/config/hypr/hyprland.lua")"
    grep -qF 'gsettings set org.gnome.desktop.interface cursor-theme Bibata-Modern-Classic' <<<"$body"
    grep -qF 'gsettings set org.gnome.desktop.interface cursor-size 24' <<<"$body"
    grep -qF 'hyprctl setcursor Bibata-Modern-Classic 24' <<<"$body"
}

equator_boxes() {
    command -v lua >/dev/null 2>&1 || skip "lua is not installed"
    run lua - "$AUSPEX_REPO/config/hypr/equator.lua" "$@" <<<'
local e = dofile(arg[1])
local n, x, y, w, h = tonumber(arg[2]), tonumber(arg[3]), tonumber(arg[4]), tonumber(arg[5]), tonumber(arg[6])
local boxes = e.boxes(n, { x = x, y = y, w = w, h = h })
print(#boxes)
for _, b in ipairs(boxes) do print(b.x .. "," .. b.y .. "," .. b.w .. "," .. b.h) end
'
    [ "$status" -eq 0 ]
}

@test "equator: 0 windows give no box" {
    equator_boxes 0 10 20 1200 800
    [ "$output" = "0" ]
}

@test "equator: 1 window fills the area" {
    equator_boxes 1 10 20 1200 800
    [ "$output" = $'1\n10,20,1200,800' ]
}

@test "equator: 2 windows are side by side" {
    equator_boxes 2 10 20 1200 800
    [ "$output" = $'2\n10,20,600,800\n610,20,600,800' ]
}

@test "equator: 3 windows are 2 top corners and the bottom half" {
    equator_boxes 3 10 20 1200 800
    [ "$output" = $'3\n10,20,600,400\n610,20,600,400\n10,420,1200,400' ]
}

@test "equator: 4 windows are the 4 corners" {
    equator_boxes 4 10 20 1200 800
    [ "$output" = $'4\n10,20,600,400\n610,20,600,400\n10,420,600,400\n610,420,600,400' ]
}

@test "equator: 5 windows are 3 on top and 2 on the bottom" {
    equator_boxes 5 10 20 1200 800
    [ "$output" = $'5\n10,20,400,400\n410,20,400,400\n810,20,400,400\n10,420,600,400\n610,420,600,400' ]
}

@test "equator: 6 windows are 3 on top and 3 on the bottom" {
    equator_boxes 6 10 20 1200 800
    [ "$output" = $'6\n10,20,400,400\n410,20,400,400\n810,20,400,400\n10,420,400,400\n410,420,400,400\n810,420,400,400' ]
}

@test "equator: boxes on an odd-size area meet with no hole and no overlap" {
    equator_boxes 3 0 0 1001 801
    [ "$output" = $'3\n0,0,500,400\n500,0,501,400\n0,400,1001,401' ]
}

@test "equator: hyprland.lua registers the layout and sets it for all workspaces" {
    f="$AUSPEX_REPO/config/hypr/hyprland.lua"
    grep -qF 'dofile(config_dir .. "equator.lua")' "$f"
    grep -qF 'hl.layout.register("equator"' "$f"
    grep -qF 'general = { layout = "lua:equator" }' "$f"
    grep -qP '^config/hypr/equator\.lua\t~/\.config/hypr/equator\.lua\tcopy\tany$' "$AUSPEX_REPO/manifest/user.tsv"
}
