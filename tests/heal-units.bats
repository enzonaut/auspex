#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    UNITS="$AUSPEX/systemd/user"
    HOOK="$AUSPEX/hooks/post-apply.d/20-systemd-user"
}

teardown() {
    auspex_test_teardown
}

# systemd_target_meta: write a generation meta.json with a systemd user target.
systemd_target_meta() {
    export AUSPEX_GEN_DIR="$TEST_TMP/gen"
    mkdir -p "$AUSPEX_GEN_DIR"
    printf '{"targets":[{"path":".config/systemd/user/auspex-heal.timer"}]}\n' >"$AUSPEX_GEN_DIR/meta.json"
}

@test "systemd-analyze verify passes on the 3 heal units and the 2 changed units" {
    command -v systemd-analyze >/dev/null || skip "systemd-analyze is missing"
    local tmp="$TEST_TMP/units" f
    mkdir -p "$tmp"
    for f in auspex-heal.service auspex-heal.timer auspex-heal-kick@.service \
        herdr-desktop.service auspex-update-check.service auspex-update-check.timer; do
        sed -e "s|%h/.local/bin/auspex|$AUSPEX/bin/auspex|" \
            -e "s|%h/.local/bin/herdr-app|/bin/true|" "$UNITS/$f" >"$tmp/$f"
    done
    cp -- "$tmp/auspex-heal-kick@.service" "$tmp/auspex-heal-kick@herdr-desktop.service.service"
    run systemd-analyze --user verify "$tmp/auspex-heal.service" "$tmp/auspex-heal.timer" \
        "$tmp/auspex-heal-kick@herdr-desktop.service.service" \
        "$tmp/herdr-desktop.service" "$tmp/auspex-update-check.service"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the heal timer fires 5 min after boot and every 30 min" {
    local t="$UNITS/auspex-heal.timer"
    grep -qx 'OnBootSec=5min' "$t"
    grep -qx 'OnUnitActiveSec=30min' "$t"
    grep -qx 'RandomizedDelaySec=2min' "$t"
    grep -qx 'WantedBy=timers.target' "$t"
}

@test "the heal service is a oneshot run with a 20 min limit and Nice=10" {
    local s="$UNITS/auspex-heal.service"
    grep -qx 'Type=oneshot' "$s"
    grep -qx 'ExecStart=%h/.local/bin/auspex heal run' "$s"
    grep -qx 'TimeoutStartSec=20min' "$s"
    grep -qx 'Nice=10' "$s"
}

@test "the heal service has no OnFailure and no [Install]" {
    refute_grep -E '^(OnFailure=|\[Install\])' "$UNITS/auspex-heal.service"
}

@test "the kick unit is a oneshot that kicks with unit-failed:%i" {
    local k="$UNITS/auspex-heal-kick@.service"
    grep -qx 'Type=oneshot' "$k"
    grep -qx 'ExecStart=%h/.local/bin/auspex heal kick unit-failed:%i' "$k"
    refute_grep -E '^(OnFailure=|\[Install\])' "$k"
}

@test "the 2 watched units have exactly 1 OnFailure kick in [Unit]" {
    local f n
    for f in herdr-desktop.service auspex-update-check.service; do
        n="$(grep -c '^OnFailure=' "$UNITS/$f")"
        [ "$n" -eq 1 ]
        grep -qx 'OnFailure=auspex-heal-kick@%n.service' "$UNITS/$f"
        run awk '/^\[/{s=$0} /^OnFailure=/{print s}' "$UNITS/$f"
        [ "$output" = "[Unit]" ]
    done
}

@test "the desktop unit keeps its restart, start limit and ExecCondition" {
    local d="$UNITS/herdr-desktop.service"
    grep -qx 'Restart=always' "$d"
    grep -qx 'StartLimitBurst=5' "$d"
    grep -qx 'StartLimitIntervalSec=60' "$d"
    grep -q '^ExecCondition=.*HYPRLAND_INSTANCE_SIGNATURE' "$d"
}

# RestartMode=normal (the default) passes through the failed state on each
# auto-restart, so OnFailure= would kick on every crash (systemd v254 NEWS).
@test "the desktop unit kicks only after the start limit (RestartMode=direct in [Service])" {
    run awk '/^\[/{s=$0} s=="[Service]" && $0=="RestartMode=direct"{n++} END{print n+0}' "$UNITS/herdr-desktop.service"
    [ "$output" = 1 ]
}

@test "no heal unit restarts (no resident daemon)" {
    refute_grep -E '^Restart=' "$UNITS/auspex-heal.service" "$UNITS/auspex-heal.timer" "$UNITS/auspex-heal-kick@.service"
}

@test "the manifest copies the 3 heal units in every session" {
    local u m="$AUSPEX/manifest/user.tsv"
    for u in auspex-heal.service auspex-heal.timer auspex-heal-kick@.service; do
        grep -qxF "systemd/user/$u	~/.config/systemd/user/$u	copy	any" "$m"
    done
}

@test "20-systemd-user enables the heal timer when its file is present" {
    make_fake systemctl
    systemd_target_meta
    mkdir -p "$HOME/.config/systemd/user"
    touch "$HOME/.config/systemd/user/auspex-heal.timer"
    run "$HOOK" 1
    [ "$status" -eq 0 ]
    run fake_calls systemctl
    [[ "$output" == *"--user daemon-reload"* ]]
    [[ "$output" == *"--user enable --now auspex-heal.timer"* ]]
}

@test "20-systemd-user does not enable the heal timer when its file is absent" {
    make_fake systemctl
    systemd_target_meta
    run "$HOOK" 1
    [ "$status" -eq 0 ]
    run fake_calls systemctl
    [[ "$output" == *"--user daemon-reload"* ]]
    [[ "$output" != *"auspex-heal.timer"* ]]
}

@test "20-systemd-user does nothing when the generation has no systemd target" {
    make_fake systemctl
    export AUSPEX_GEN_DIR="$TEST_TMP/gen"
    mkdir -p "$AUSPEX_GEN_DIR" "$HOME/.config/systemd/user"
    printf '{"targets":[{"path":".config/hypr/hyprland.lua"}]}\n' >"$AUSPEX_GEN_DIR/meta.json"
    touch "$HOME/.config/systemd/user/auspex-heal.timer"
    run "$HOOK" 1
    [ "$status" -eq 0 ]
    [ -z "$(fake_calls systemctl)" ]
}
