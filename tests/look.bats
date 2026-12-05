#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031 # Each test exports its own variables.

load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"
SIG="bbbb_1700000500_new"

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP AUSPEX_HYPRCTL GRIM_FAIL GRIM_NOFILE
    export AUSPEX_PROC="$TEST_TMP/proc"
    mkdir -p "$AUSPEX_PROC/4242"
    export AUSPEX_GRIM="$BATS_TEST_DIRNAME/fixtures/look/grim"
    export AUSPEX_LOOK_DIR="$TEST_TMP/look"
    make_fake hyprctl "case \"\$*\" in
        \"instances -j\") cat \"$FIX/hypr-instances.json\" ;;
        \"-i $SIG -j monitors all\") cat \"$FIX/hypr-monitors.json\" ;;
        \"-i $SIG -j clients\") cat \"$FIX/hypr-clients.json\" ;;
        \"-i $SIG -j activewindow\") cat \"$FIX/hypr-activewindow.json\" ;;
        *) echo \"unexpected: \$*\" >&2; exit 9 ;;
    esac"
}

teardown() {
    auspex_test_teardown
}

look() {
    run --separate-stderr "$AUSPEX/bin/auspex-look" "$@"
}

grim_args() {
    fake_calls grim | sed 's/ [^ ]*$//'
}

@test "look screen captures the focused monitor at factor 0.4 for 5120x2160 scale 1" {
    look screen
    [ "$status" -eq 0 ]
    [ "$(grim_args)" = "-o DP-1 -s 0.4" ]
    [[ "$output" == "$AUSPEX_LOOK_DIR"/look-*Z-1.png ]]
    [ -s "$output" ]
    [ "$stderr" = "" ]
}

@test "look with no target is look screen" {
    look
    [ "$status" -eq 0 ]
    [ "$(grim_args)" = "-o DP-1 -s 0.4" ]
}

@test "look screen --json gives the keys and the computed size" {
    look screen --json
    [ "$status" -eq 0 ]
    [ "$(jq -r 'keys_unsorted | join(",")' <<<"$output")" = "path,target,monitor,width,height,region" ]
    [ "$(jq -c '[.target, .monitor, .width, .height, .region]' <<<"$output")" = '["screen","DP-1",2048,864,false]' ]
    [ -s "$(jq -r .path <<<"$output")" ]
}

@test "look active captures the activewindow geometry" {
    look active
    [ "$status" -eq 0 ]
    [ "$(grim_args)" = "-g 0,0 2560x2160 -s 0.8" ]
    [ "$stderr" = "region capture" ]
    [ -s "$output" ]
}

@test "look active --json is a region of 2048x1728" {
    look active --json
    [ "$status" -eq 0 ]
    [ "$(jq -c '[.target, .monitor, .width, .height, .region]' <<<"$output")" = '["active","DP-1",2048,1728,true]' ]
    [ "$stderr" = "" ]
}

@test "look all captures the box around the enabled monitors" {
    look all --json
    [ "$status" -eq 0 ]
    [ "$(grim_args)" = "-s 0.2857142857142857" ]
    [ "$(jq -c '[.monitor, .width, .height, .region]' <<<"$output")" = '[null,2048,617,false]' ]
}

@test "look <selector> captures a visible window at its monitor scale" {
    look title:build --json
    [ "$status" -eq 0 ]
    [ "$(grim_args)" = "-g 0,0 1280x1440 -s 1.25" ]
    [ "$(jq -c '[.target, .monitor, .width, .height, .region]' <<<"$output")" = '["title:build","DP-2",1600,1800,true]' ]
}

@test "look <selector> on a hidden workspace exits 5 and does not capture" {
    look firefox
    [ "$status" -eq 5 ]
    [ "$stderr" = "window 'firefox' is not visible (workspace 2)" ]
    [ "$(fake_calls grim)" = "" ]
    refute_grep ' dispatch ' "$CALLS/hyprctl"
}

@test "look <selector> that matches 2 windows exits 5 with the candidates" {
    look kitty --json
    [ "$status" -eq 5 ]
    [ "$(jq length <<<"$output")" -eq 2 ]
    [ "$(fake_calls grim)" = "" ]
}

@test "look makes the folder 0700 and the file 0600" {
    mkdir -m 0755 "$AUSPEX_LOOK_DIR"
    look
    [ "$status" -eq 0 ]
    [ "$(stat -c %a "$AUSPEX_LOOK_DIR")" = 700 ]
    [ "$(stat -c %a "$output")" = 600 ]
}

@test "look deletes look files older than 15 minutes and keeps other files" {
    mkdir -m 0700 "$AUSPEX_LOOK_DIR"
    for i in $(seq 1 25); do
        touch -d "$((20 + i)) minutes ago" "$AUSPEX_LOOK_DIR/look-old-$i.png"
    done
    for i in 1 2 3; do
        touch -d "$i minutes ago" "$AUSPEX_LOOK_DIR/look-new-$i.png"
    done
    touch -d "2 hours ago" "$AUSPEX_LOOK_DIR/notes.txt"
    look
    [ "$status" -eq 0 ]
    [ "$(find "$AUSPEX_LOOK_DIR" -name 'look-*.png' -mmin +15 | wc -l)" -eq 0 ]
    [ "$(find "$AUSPEX_LOOK_DIR" -name 'look-new-*.png' | wc -l)" -eq 3 ]
    [ -f "$AUSPEX_LOOK_DIR/notes.txt" ]
}

@test "look keeps only the 20 newest look files before the capture" {
    mkdir -m 0700 "$AUSPEX_LOOK_DIR"
    for i in $(seq 1 25); do
        touch -d "$((i * 10)) seconds ago" "$AUSPEX_LOOK_DIR/look-young-$i.png"
    done
    look
    [ "$status" -eq 0 ]
    [ "$(find "$AUSPEX_LOOK_DIR" -name 'look-young-*.png' | wc -l)" -eq 20 ]
    for i in $(seq 1 20); do [ -f "$AUSPEX_LOOK_DIR/look-young-$i.png" ]; done
    [ -f "$output" ]
}

@test "look does not follow a link in the folder" {
    mkdir -m 0700 "$AUSPEX_LOOK_DIR" "$TEST_TMP/outside"
    touch -d "1 hour ago" "$TEST_TMP/outside/look-target.png"
    ln -s "$TEST_TMP/outside/look-target.png" "$AUSPEX_LOOK_DIR/look-link.png"
    ln -s "$TEST_TMP/outside" "$AUSPEX_LOOK_DIR/look-dir.png"
    look
    [ "$status" -eq 0 ]
    [ -f "$TEST_TMP/outside/look-target.png" ]
    [ -L "$AUSPEX_LOOK_DIR/look-link.png" ]
}

@test "look on KDE exits 4" {
    export XDG_CURRENT_DESKTOP=KDE
    look
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"works only on Hyprland"* ]]
    [ "$(fake_calls grim)" = "" ]
}

@test "look with no grim exits 3 and names grim" {
    export AUSPEX_GRIM=/nonexistent
    look
    [ "$status" -eq 3 ]
    [ "$stderr" = "grim is not installed (package grim)" ]
}

@test "look with 2 targets or an unknown option exits 2" {
    look screen active
    [ "$status" -eq 2 ]
    look --bogus
    [ "$status" -eq 2 ]
}

@test "look exits 1 when grim fails" {
    export GRIM_FAIL=1
    look
    [ "$status" -eq 1 ]
    [ "$stderr" = "grim failed: grim: failed to create screencopy" ]
}

@test "look exits 1 when grim writes no file" {
    export GRIM_NOFILE=1
    look
    [ "$status" -eq 1 ]
    [ "$stderr" = "grim wrote no file" ]
}
