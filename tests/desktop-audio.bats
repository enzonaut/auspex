#!/usr/bin/env bats

load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP AUSPEX_WPCTL AUSPEX_PW_DUMP
    use_dump pw-dump.json
    make_fake wpctl 'case "$*" in
        "get-volume 57") echo "Volume: 0.20" ;;
        "get-volume 63") echo "Volume: 0.55 [MUTED]" ;;
        "get-volume 64") echo "Volume: 1.00" ;;
        "get-volume @DEFAULT_AUDIO_SINK@") echo "Volume: 0.40" ;;
    esac'
}

teardown() {
    auspex_test_teardown
}

# use_dump <fixture>: a pw-dump that prints this fixture.
use_dump() {
    make_fake pw-dump "cat \"$FIX/$1\""
}

audio() {
    local cmd="$1"
    shift
    run "$AUSPEX/bin/auspex-audio-$cmd" "$@"
}

@test "audio list prints a table of the sinks with the default marked" {
    audio list
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "ID  DEFAULT  VOLUME  MUTED  NAME" ]
    [ "${lines[1]}" = "57  *        20%     no     Speakers (alsa_output.pci-0000_00_1f.3.analog-stereo)" ]
    [ "${lines[2]}" = "63           55%     yes    HDMI Output (alsa_output.pci-0000_01_00.1.hdmi-stereo)" ]
    [ "${#lines[@]}" -eq 3 ]
}

@test "audio list --json gives one object per sink" {
    audio list --json
    [ "$status" -eq 0 ]
    [ "$output" = '[{"id":57,"name":"alsa_output.pci-0000_00_1f.3.analog-stereo","description":"Speakers","default":true,"volume":20,"muted":false},{"id":63,"name":"alsa_output.pci-0000_01_00.1.hdmi-stereo","description":"HDMI Output","default":false,"volume":55,"muted":true}]' ]
}

@test "audio list takes the default from default.audio.sink, not the configured sink" {
    audio list --json
    [ "$(jq -r '.[] | select(.default) | .id' <<<"$output")" = 57 ]
}

@test "audio list with an extra argument exits 2" {
    audio list extra
    [ "$status" -eq 2 ]
    [[ "$output" == "usage: auspex audio list"* ]]
}

@test "audio output with an id sets that sink as default" {
    audio output 63
    [ "$status" -eq 0 ]
    [ "$output" = "default output: HDMI Output (63)" ]
    fake_calls wpctl | grep -qx "set-default 63"
}

@test "audio output matches part of the description, with any case" {
    audio output speak --json
    [ "$status" -eq 0 ]
    [ "$(jq -c '{id,default}' <<<"$output")" = '{"id":57,"default":true}' ]
    fake_calls wpctl | grep -qx "set-default 57"
}

@test "audio output matches the node name exactly" {
    audio output alsa_output.pci-0000_01_00.1.hdmi-stereo
    [ "$status" -eq 0 ]
    fake_calls wpctl | grep -qx "set-default 63"
}

@test "audio output with an ambiguous name exits 5 and lists the candidates" {
    use_dump pw-dump-two-speakers.json
    audio output speak
    [ "$status" -eq 5 ]
    [ "${lines[0]}" = "'speak' matches 2 items:" ]
    [[ "$output" == *"Desk Speakers"* ]]
    refute_grep -q set-default "$CALLS/wpctl"
}

@test "audio output with no match exits 5" {
    audio output nothing-like-this
    [ "$status" -eq 5 ]
    [ "$output" = "no match for 'nothing-like-this'" ]
}

@test "audio output with no argument exits 2" {
    audio output
    [ "$status" -eq 2 ]
    [[ "$output" == "usage: auspex audio output"* ]]
}

@test "audio volume 40 sets the volume with a limit of 1.0" {
    audio volume 40
    [ "$status" -eq 0 ]
    [ "$output" = "volume 40%" ]
    fake_calls wpctl | grep -qx "set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 40%"
}

@test "audio volume +5 and -5 change the volume by steps" {
    audio volume +5
    [ "$status" -eq 0 ]
    audio volume -5 --json
    [ "$status" -eq 0 ]
    [ "$output" = '{"volume":40,"muted":false}' ]
    fake_calls wpctl | grep -qx "set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"
    fake_calls wpctl | grep -qx "set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%-"
}

@test "audio volume above 100 or not a number exits 2 and changes nothing" {
    audio volume 140
    [ "$status" -eq 2 ]
    audio volume loud
    [ "$status" -eq 2 ]
    [ ! -e "$CALLS/wpctl" ]
}

@test "audio mute with no argument toggles" {
    audio mute
    [ "$status" -eq 0 ]
    [ "$output" = "not muted" ]
    fake_calls wpctl | grep -qx "set-mute @DEFAULT_AUDIO_SINK@ toggle"
}

@test "audio mute on and off pass 1 and 0" {
    make_fake wpctl 'echo "Volume: 0.40 [MUTED]"'
    audio mute on
    [ "$status" -eq 0 ]
    [ "$output" = "muted" ]
    audio mute off --json
    [ "$output" = '{"volume":40,"muted":true}' ]
    fake_calls wpctl | grep -qx "set-mute @DEFAULT_AUDIO_SINK@ 1"
    fake_calls wpctl | grep -qx "set-mute @DEFAULT_AUDIO_SINK@ 0"
}

@test "audio mute with a bad value exits 2" {
    audio mute maybe
    [ "$status" -eq 2 ]
}

@test "a missing wpctl exits 3 and names wireplumber" {
    AUSPEX_WPCTL=/nonexistent audio list
    [ "$status" -eq 3 ]
    [ "$output" = "wpctl is not installed (package wireplumber)" ]
}

@test "a failing wpctl exits 1 with an empty stdout" {
    make_fake wpctl 'echo "no such object" >&2; exit 1'
    run --separate-stderr "$AUSPEX/bin/auspex-audio-volume" 30
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "wpctl failed: no such object" ]
}

@test "audio --help prints the usage and exits 0" {
    audio volume --help
    [ "$status" -eq 0 ]
    [ "$output" = "usage: auspex audio volume <percent>|+<n>|-<n> [--json]" ]
}
