#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # Each test exports its own XDG_CURRENT_DESKTOP.

load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"
SIG="bbbb_1700000500_new"

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP AUSPEX_HYPRCTL
    export AUSPEX_PROC="$TEST_TMP/proc"
    mkdir -p "$AUSPEX_PROC/4242"
    cp "$FIX/hypr-clients.json" "$TEST_TMP/clients.json"
    use_hypr
}

teardown() {
    auspex_test_teardown
}

# use_hypr [<dispatch body>]: a hyprctl that serves the hypr* fixtures. A
# hl.dsp.window.move call moves the window in $TEST_TMP/clients.json.
use_hypr() {
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        \"-i $SIG -j monitors all\") cat \"$FIX/hypr-monitors.json\" ;;
        \"-i $SIG -j clients\") cat \"$TEST_TMP/clients.json\" ;;
        \"-i $SIG -j activewindow\") cat \"$FIX/hypr-activewindow.json\" ;;
        \"-i $SIG dispatch hl.dsp.window.move(\"*)
            a=\"\$(grep -o '0x[0-9a-f]*' <<<\"\$4\")\"
            n=\"\$(grep -o 'workspace = .[0-9]*' <<<\"\$4\" | tr -dc 0-9)\"
            jq --arg a \"\$a\" --arg n \"\$n\" \\
                'map(if .address == \$a then .workspace.name = \$n else . end)' \\
                \"$TEST_TMP/clients.json\" >\"$TEST_TMP/clients.new\"
            mv \"$TEST_TMP/clients.new\" \"$TEST_TMP/clients.json\"
            ${1:-echo ok} ;;
        \"-i $SIG dispatch \"*) ${1:-echo ok} ;;
        *) echo \"unexpected: \$*\" >&2; exit 9 ;;
    esac"
}

hy() {
    local cmd="$1"
    shift
    run --separate-stderr "$AUSPEX/bin/auspex-$cmd" "$@"
}

dispatches() {
    fake_calls hyprctl | grep ' dispatch ' || true
}

@test "display list prints a table of all monitors" {
    hy display-list
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "NAME      MODE              SCALE  POSITION  FOCUSED  VRR  DESCRIPTION" ]
    [ "${lines[1]}" = "DP-1      5120x2160@165.00  1      0,0       yes      yes  LG Electronics LG ULTRAGEAR+ 0x0001" ]
    [ "${lines[2]}" = "DP-2      2560x1440@60.00   1.25   5120,0    no       no   Dell Inc. DELL U2720Q 0x0002" ]
    [ "${lines[3]}" = "HDMI-A-1  disabled          1      0,0       no       no   Samsung Electric Company TV 0x0003" ]
    [ "${#lines[@]}" -eq 4 ]
}

@test "display list --json gives the monitor objects" {
    hy display-list --json
    [ "$status" -eq 0 ]
    [ "$(jq -c '.[0]' <<<"$output")" = '{"name":"DP-1","description":"LG Electronics LG ULTRAGEAR+ 0x0001","width":5120,"height":2160,"refresh":164.999,"scale":1,"x":0,"y":0,"focused":true,"vrr":true,"disabled":false,"dpms":true,"workspace":"1"}' ]
    [ "$(jq -c 'map(.name)' <<<"$output")" = '["DP-1","DP-2","HDMI-A-1"]' ]
    [ "$(jq -c '.[2] | [.disabled, .workspace]' <<<"$output")" = '[true,""]' ]
}

@test "display list uses the newest instance signature" {
    hy display-list
    [ "$status" -eq 0 ]
    fake_calls hyprctl | grep -qx -- "-i $SIG -j monitors all"
}

@test "display list exits 4 on KDE and names KDE Plasma" {
    export XDG_CURRENT_DESKTOP=KDE
    hy display-list
    [ "$status" -eq 4 ]
    [ "$stderr" = "auspex display list works only on Hyprland; this session is KDE Plasma" ]
    [ -z "$(fake_calls hyprctl)" ]
}

@test "window list exits 4 when hyprctl lists no instance" {
    make_fake hyprctl 'echo "[]"'
    hy window-list
    [ "$status" -eq 4 ]
    [ "$stderr" = "auspex window list works only on Hyprland; no running Hyprland instance" ]
}

@test "display list exits 4 when the newest instance pid is dead" {
    rmdir "$AUSPEX_PROC/4242"
    hy display-list
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"no running Hyprland instance" ]]
}

@test "display list exits 3 when hyprctl is not installed" {
    export AUSPEX_HYPRCTL="$TEST_TMP/no-such-hyprctl"
    hy display-list
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"hyprctl is not installed (package hyprland)"* ]]
}

@test "display list exits 1 when hyprctl gives output that is not JSON" {
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        *) echo 'no such command' ;;
    esac"
    hy display-list
    [ "$status" -eq 1 ]
    [ "$stderr" = "hyprctl -j monitors all gave output that is not JSON" ]
}

@test "window list prints the mapped windows and marks the focused one" {
    hy window-list
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "ADDRESS         FOCUSED  WORKSPACE  MONITOR  CLASS      TITLE" ]
    [ "${lines[1]}" = "0x55d0000a1000  yes      1          DP-1     herdr-app  Herdr" ]
    [ "${lines[2]}" = "0x55d0000b2000  no       2          DP-1     firefox    Arch Linux - News: the 2026 release notes and the changes - " ]
    [ "${lines[3]}" = "0x55d0000c3000  no       3          DP-2     kitty      build: make test" ]
    [ "${lines[4]}" = "0x55d0000d4000  no       3          DP-2     kitty      journal logs" ]
    [ "${#lines[@]}" -eq 5 ]
}

@test "window list --json leaves out the unmapped window" {
    hy window-list --json
    [ "$status" -eq 0 ]
    [ "$(jq -c 'map(.class)' <<<"$output")" = '["herdr-app","firefox","kitty","kitty"]' ]
    [ "$(jq -c '.[3]' <<<"$output")" = '{"address":"0x55d0000d4000","class":"kitty","title":"journal logs","workspace":"3","monitor":"DP-2","focused":false,"floating":true,"fullscreen":0,"pid":4300}' ]
}

@test "window list marks no window focused when activewindow is empty" {
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        *\" -j monitors all\") cat \"$FIX/hypr-monitors.json\" ;;
        *\" -j clients\") cat \"$FIX/hypr-clients.json\" ;;
        *\" -j activewindow\") echo '{}' ;;
    esac"
    hy window-list --json
    [ "$status" -eq 0 ]
    [ "$(jq -c 'map(select(.focused)) | length' <<<"$output")" = 0 ]
}

focus_call() {
    printf '%s' "-i $SIG dispatch hl.dsp.focus({ window = 'address:$1' })"
}

@test "window focus by class dispatches hl.dsp.focus with the address only" {
    hy window-focus firefox
    [ "$status" -eq 0 ]
    [ "$output" = "focused firefox: Arch Linux - News: the 2026 release notes and the changes - Mozilla Firefox (workspace 2)" ]
    [ "$(dispatches)" = "$(focus_call 0x55d0000b2000)" ]
}

@test "window focus --json gives the window with focused true" {
    hy window-focus title:journal --json
    [ "$status" -eq 0 ]
    [ "$(jq -c '[.address, .focused]' <<<"$output")" = '["0x55d0000d4000",true]' ]
    [ "$(dispatches)" = "$(focus_call 0x55d0000d4000)" ]
}

@test "window focus matches each selector form" {
    local sel want
    while IFS=' ' read -r sel want; do
        rm -f "$CALLS/hyprctl"
        hy window-focus "$sel"
        [ "$status" -eq 0 ] || { echo "selector $sel: exit $status: $stderr"; return 1; }
        [ "$(dispatches)" = "$(focus_call "$want")" ] ||
            { echo "selector $sel: $(dispatches)"; return 1; }
    done <<'EOF'
address:0x55D0000C3000 0x55d0000c3000
class:HERDR-APP 0x55d0000a1000
title:Make 0x55d0000c3000
pid:4300 0x55d0000d4000
Firefox 0x55d0000b2000
notes 0x55d0000b2000
EOF
}

@test "window focus never passes the selector text to hyprctl" {
    hy window-focus 'title:journal; exec rm'
    [ "$status" -eq 5 ]
    refute_grep -F 'journal' "$CALLS/hyprctl"
    [ -z "$(dispatches)" ]
}

@test "window focus exits 5 and lists the candidates on 2 matches" {
    hy window-focus kitty
    [ "$status" -eq 5 ]
    [ "${stderr_lines[0]}" = "'kitty' matches 2 items:" ]
    [ "${stderr_lines[1]}" = "0x55d0000c3000  no  3  DP-2  kitty  build: make test" ]
    [ "${stderr_lines[2]}" = "0x55d0000d4000  no  3  DP-2  kitty  journal logs" ]
    [ -z "$(dispatches)" ]
}

@test "window focus --json prints the candidate array on 2 matches" {
    hy window-focus kitty --json
    [ "$status" -eq 5 ]
    [ "$(jq -c 'map(.address)' <<<"$output")" = '["0x55d0000c3000","0x55d0000d4000"]' ]
}

@test "window focus exits 5 for an unmapped window" {
    hy window-focus steam
    [ "$status" -eq 5 ]
    [ "$stderr" = "no match for 'steam'" ]
    [ -z "$(dispatches)" ]
}

@test "window focus exits 1 when dispatch does not print ok" {
    use_hypr "echo 'No such window found'"
    hy window-focus firefox
    [ "$status" -eq 1 ]
    [ "$stderr" = "hyprctl dispatch $(focus_call 0x55d0000b2000 | cut -d' ' -f4-) failed: No such window found" ]
}

@test "window focus exits 2 without a selector" {
    hy window-focus
    [ "$status" -eq 2 ]
    [[ "$stderr" == "usage: auspex window focus <selector> [--json]" ]]
}

@test "window move dispatches hl.dsp.window.move with the address and no follow" {
    hy window-move firefox 4
    [ "$status" -eq 0 ]
    [ "$output" = "moved firefox to workspace 4" ]
    [ "$(dispatches)" = "-i $SIG dispatch hl.dsp.window.move({ window = 'address:0x55d0000b2000', workspace = '4', follow = false })" ]
}

@test "window move --json gives the window read again after the move" {
    hy window-move pid:4200 7 --json
    [ "$status" -eq 0 ]
    [ "$(jq -c '[.address, .workspace]' <<<"$output")" = '["0x55d0000c3000","7"]' ]
}

@test "window move exits 2 when the workspace is not a positive number" {
    local ws
    for ws in x 0 -1 1.5 '4,address:0x1' ''; do
        hy window-move firefox "$ws"
        [ "$status" -eq 2 ] || { echo "workspace '$ws': exit $status"; return 1; }
    done
    [ -z "$(fake_calls hyprctl)" ]
}

@test "window move exits 1 when the window did not reach the workspace" {
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        *\" -j monitors all\") cat \"$FIX/hypr-monitors.json\" ;;
        *\" -j clients\") cat \"$FIX/hypr-clients.json\" ;;
        *\" -j activewindow\") cat \"$FIX/hypr-activewindow.json\" ;;
        *\" dispatch \"*) echo ok ;;
    esac"
    hy window-move firefox 4
    [ "$status" -eq 1 ]
    [ "$stderr" = "window 0x55d0000b2000 is on workspace 2, not 4" ]
}

@test "window move exits 1 when the window is gone after the move" {
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        *\" -j monitors all\") cat \"$FIX/hypr-monitors.json\" ;;
        *\" -j clients\") if [ -e \"$TEST_TMP/moved\" ]; then echo '[]'; else cat \"$FIX/hypr-clients.json\"; fi ;;
        *\" -j activewindow\") cat \"$FIX/hypr-activewindow.json\" ;;
        *\" dispatch \"*) touch \"$TEST_TMP/moved\"; echo ok ;;
    esac"
    hy window-move firefox 4
    [ "$status" -eq 1 ]
    [ "$stderr" = "window 0x55d0000b2000 is gone" ]
}

@test "window move exits 4 on KDE before any hyprctl call" {
    export XDG_CURRENT_DESKTOP=KDE
    hy window-move firefox 4
    [ "$status" -eq 4 ]
    [ "$stderr" = "auspex window move works only on Hyprland; this session is KDE Plasma" ]
    [ -z "$(fake_calls hyprctl)" ]
}
