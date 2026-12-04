#!/usr/bin/env bats

load test_helper
load fixtures/apply/helper

start_call='--user start --no-block auspex-heal.service'

setup() {
    apply_test_setup
    unset AUSPEX_HEAL AUSPEX_HEAL_RUN
    export XDG_CURRENT_DESKTOP=Hyprland
    printf '[{"instance":"sigA","time":100,"pid":%s,"wl_socket":"wayland-1"}]\n' $$ >"$TEST_TMP/instances.json"
    # shellcheck disable=SC2016
    make_fake hyprctl '[[ "$*" == "instances -j" ]] && cat "$TEST_TMP/instances.json"; exit 0'
    cp "$AUSPEX_REPO/hooks/post-apply.d/90-heal-kick" "$AUSPEX/hooks/post-apply.d/"
    cp "$AUSPEX_REPO/hooks/post-undo.d/90-heal-kick" "$AUSPEX/hooks/post-undo.d/"
    repo_commit "heal hooks"
}

teardown() {
    auspex_test_teardown
}

triggers() {
    cat "$AUSPEX_STATE/heal/triggers" 2>/dev/null || true
}

@test "apply kicks self-heal with apply:<gen>" {
    run auspex apply
    [ "$status" -eq 0 ]
    [ "$(fake_calls systemctl | grep -cxF -- "$start_call")" -eq 1 ]
    [ "$(triggers | grep -cP '\tapply:1$')" -eq 1 ]
    [ "$(triggers | wc -l)" -eq 1 ]
}

@test "apply kicks self-heal also when AUSPEX_ACTOR=agent" {
    AUSPEX_ACTOR=agent run auspex apply
    [ "$status" -eq 0 ]
    [ "$(triggers | grep -cP '\tapply:1$')" -eq 1 ]
}

@test "undo kicks self-heal with undo:<new gen>" {
    auspex apply
    run auspex undo
    [ "$status" -eq 0 ]
    [ "$(triggers | grep -cP '\tundo:2$')" -eq 1 ]
    [ "$(fake_calls systemctl | grep -cxF -- "$start_call")" -eq 2 ]
}

@test "with heal/off, apply records no trigger and starts no unit" {
    mkdir -p "$AUSPEX_STATE/heal"
    touch "$AUSPEX_STATE/heal/off"
    run auspex apply
    [ "$status" -eq 0 ]
    [ -z "$(triggers)" ]
    [ -z "$(fake_calls systemctl | grep -F -- start || true)" ]
}

@test "a broken auspex-heal does not fail the apply" {
    add_command auspex-heal 2 'exit 1'
    repo_commit "broken heal"
    run auspex apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"generation 1"* ]]
    [[ "$output" != *"hook 90-heal-kick failed"* ]]
    [ -z "$(triggers)" ]
}
