#!/usr/bin/env bats

load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP AUSPEX_NMCLI
    use_wifi nmcli-wifi.txt
}

teardown() {
    auspex_test_teardown
}

# use_wifi <fixture>: make a fake nmcli that prints the fixtures, with the
# given fixture for the Wi-Fi list.
use_wifi() {
    make_fake nmcli "case \"\$*\" in
        \"-t -f STATE,CONNECTIVITY general\") cat \"$FIX/nmcli-general.txt\" ;;
        \"-t -f DEVICE,TYPE,STATE,CONNECTION device\") cat \"$FIX/nmcli-device.txt\" ;;
        \"-t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no\") cat \"$FIX/$1\" ;;
        *) echo \"unexpected: \$*\" >&2; exit 9 ;;
    esac"
}

net() {
    local cmd="$1"
    shift
    run "$AUSPEX/bin/auspex-net-$cmd" "$@"
}

@test "net state prints the state line and a table of the devices" {
    net state
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "STATE      connected (full)" ]
    [ "${lines[1]}" = "DEVICE     TYPE      STATE      CONNECTION" ]
    [ "${lines[2]}" = "eno2       ethernet  connected  Wired connection 1" ]
    [ "${lines[3]}" = "wlp0s20f3  wifi      connected  Cafe:Guest" ]
    [ "${lines[4]%"${lines[4]##*[! ]}"}" = "tun0       tun       unmanaged" ]
    [ "${#lines[@]}" -eq 5 ]
}

@test "net state --json gives the state, connectivity and devices with null for no connection" {
    net state --json
    [ "$status" -eq 0 ]
    [ "$output" = '{"state":"connected","connectivity":"full","devices":[{"device":"eno2","type":"ethernet","state":"connected","connection":"Wired connection 1"},{"device":"wlp0s20f3","type":"wifi","state":"connected","connection":"Cafe:Guest"},{"device":"tun0","type":"tun","state":"unmanaged","connection":null}]}' ]
}

@test "net state removes the nmcli escape from a colon in a field" {
    net state --json
    [ "$status" -eq 0 ]
    [ "$(jq -r '.devices[1].connection' <<<"$output")" = "Cafe:Guest" ]
}

@test "net wifi prints a table sorted by signal with the hidden SSID marked" {
    net wifi
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "IN-USE  SIGNAL  SECURITY  SSID" ]
    [ "${lines[1]}" = "*       72      WPA2      Home" ]
    [ "${lines[2]}" = "        64      WPA3      (hidden)" ]
    [ "${lines[3]}" = "        50      --        Open Net" ]
    [ "${lines[4]}" = "        30      WPA2      Low Net" ]
    [ "${#lines[@]}" -eq 5 ]
}

@test "net wifi --json gives the networks with null for a hidden SSID" {
    net wifi --json
    [ "$status" -eq 0 ]
    [ "$output" = '[{"ssid":"Home","signal":72,"security":"WPA2","in_use":true},{"ssid":null,"signal":64,"security":"WPA3","in_use":false},{"ssid":"Open Net","signal":50,"security":"","in_use":false},{"ssid":"Low Net","signal":30,"security":"WPA2","in_use":false}]' ]
}

@test "net wifi does not start a new scan" {
    net wifi
    [ "$status" -eq 0 ]
    [ "$(fake_calls nmcli)" = "-t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no" ]
}

@test "net wifi with no networks exits 0 with an empty array" {
    use_wifi nmcli-wifi-empty.txt
    net wifi --json
    [ "$status" -eq 0 ]
    [ "$output" = "[]" ]
}

@test "a failing nmcli exits 1 with an empty stdout" {
    make_fake nmcli 'echo "NetworkManager is not running" >&2; exit 8'
    run --separate-stderr "$AUSPEX/bin/auspex-net-state"
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
    [ "$stderr" = "nmcli failed: NetworkManager is not running" ]
}

@test "a failing nmcli in net wifi exits 1" {
    make_fake nmcli 'echo "NetworkManager is not running" >&2; exit 8'
    run --separate-stderr "$AUSPEX/bin/auspex-net-wifi" --json
    [ "$status" -eq 1 ]
    [ "$output" = "" ]
}

@test "a missing nmcli exits 3 and names the networkmanager package" {
    AUSPEX_NMCLI=/nonexistent net state
    [ "$status" -eq 3 ]
    [ "$output" = "nmcli is not installed (package networkmanager)" ]
}

@test "an extra argument is a usage error" {
    net wifi extra
    [ "$status" -eq 2 ]
    [ "$output" = "usage: auspex net wifi [--json]" ]
}

@test "net state --help prints the usage and exits 0" {
    net state --help
    [ "$status" -eq 0 ]
    [ "$output" = "usage: auspex net state [--json]" ]
}
