#!/usr/bin/env bats

load test_helper

setup() {
    UNIT="$AUSPEX_REPO/systemd/user/herdr-desktop.service"
    MANIFEST="$AUSPEX_REPO/manifest/user.tsv"
}

@test "the desktop unit restarts the herdr app always, after 1 s" {
    grep -qx 'Restart=always' "$UNIT"
    grep -qx 'RestartSec=1' "$UNIT"
}

@test "the desktop unit stops a crash loop after 5 starts in 60 s" {
    grep -qx 'StartLimitBurst=5' "$UNIT"
    grep -qx 'StartLimitIntervalSec=60' "$UNIT"
}

@test "the desktop unit runs only inside Hyprland" {
    run grep '^ExecCondition=' "$UNIT"
    [ "$status" -eq 0 ]
    [[ "$output" == *'HYPRLAND_INSTANCE_SIGNATURE'* ]]
    [[ "$output" == *'test -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY"'* ]]
}

@test "the desktop unit starts the herdr app" {
    grep -qx 'ExecStart=%h/.local/bin/herdr-app' "$UNIT"
}

@test "the desktop unit is never enabled: no [Install], no WantedBy, no PartOf" {
    run grep -E '^(\[Install\]|WantedBy=|PartOf=)' "$UNIT"
    [ "$status" -eq 1 ]
}

@test "the manifest copies the desktop unit in every session" {
    grep -qxP 'systemd/user/herdr-desktop\.service\t~/\.config/systemd/user/herdr-desktop\.service\tcopy\tany' "$MANIFEST"
}
