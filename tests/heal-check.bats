#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    REPO="$TEST_TMP/repo"
    mkdir -p "$REPO"
    tar -C "$AUSPEX_REPO" --exclude=.git --exclude=.worktrees -cf - . | tar -C "$REPO" -xf -
}

teardown() {
    auspex_test_teardown
}

@test "auspex-check-heal passes on the repo" {
    command -v systemd-analyze >/dev/null || skip "systemd-analyze is missing"
    command -v bats >/dev/null || skip "bats is missing"
    AUSPEX="$REPO" run "$REPO/bin/auspex-check-heal"
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ok   hyprland.lua has the config.reloaded hook above the first dofile"* ]]
}

@test "auspex-check-heal fails when the config.reloaded hook is below the first dofile" {
    command -v systemd-analyze >/dev/null || skip "systemd-analyze is missing"
    command -v bats >/dev/null || skip "bats is missing"
    local lua="$REPO/config/hypr/hyprland.lua"
    { printf 'dofile(config_dir .. "early.lua")\n'; cat "$lua"; } >"$TEST_TMP/hyprland.lua"
    cp -- "$TEST_TMP/hyprland.lua" "$lua"
    AUSPEX="$REPO" run "$REPO/bin/auspex-check-heal"
    echo "$output"
    [ "$status" -ne 0 ]
    [ "$status" -ne 77 ]
    [[ "$output" == *"FAIL hyprland.lua config.reloaded hook"* ]]
}

@test "auspex-check-heal exits 77 when bats is missing" {
    local bin="$TEST_TMP/bin" tool
    mkdir -p "$bin"
    for tool in bash dirname readlink systemd-analyze jq; do
        ln -s "$(command -v "$tool")" "$bin/$tool"
    done
    AUSPEX="$REPO" PATH="$bin" run "$REPO/bin/auspex-check-heal"
    echo "$output"
    [ "$status" -eq 77 ]
    [[ "${lines[-1]}" == "bats is missing"* ]]
}
