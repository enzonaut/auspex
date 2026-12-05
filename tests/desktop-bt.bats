#!/usr/bin/env bats

load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP AUSPEX_BLUETOOTHCTL AUSPEX_BT_TIMEOUT
    use_bt bt-show.txt bt-paired.txt bt-info-yes.txt
}

teardown() {
    auspex_test_teardown
}

# use_bt <show fixture> <paired fixture> <info fixture> [<connect body>]
use_bt() {
    make_fake bluetoothctl "case \"\$*\" in
        show) cat \"$FIX/$1\" ;;
        \"devices Paired\") cat \"$FIX/$2\" ;;
        \"devices Connected\") cat \"$FIX/bt-connected.txt\" ;;
        \"info \"*) cat \"$FIX/$3\" ;;
        \"connect \"*) ${4:-echo 'Connection successful'} ;;
        \"disconnect \"*) echo 'Disconnection successful' ;;
        *) echo \"unexpected: \$*\" >&2; exit 9 ;;
    esac"
}

bt() {
    local cmd="$1"
    shift
    run --separate-stderr "$AUSPEX/bin/auspex-bt-$cmd" "$@"
}

@test "bt list prints the power line and a table of paired devices" {
    bt list
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "POWERED yes" ]
    [ "${lines[1]}" = "MAC                CONNECTED  NAME" ]
    [ "${lines[2]}" = "AA:BB:CC:DD:EE:01  yes        WH-1000XM4 Headset" ]
    [ "${lines[3]}" = "AA:BB:CC:DD:EE:02  no         MX Keys" ]
    [ "${#lines[@]}" -eq 4 ]
}

@test "bt list --json marks the 1 connected device of 2 paired devices" {
    bt list --json
    [ "$status" -eq 0 ]
    [ "$output" = '{"powered":true,"devices":[{"mac":"AA:BB:CC:DD:EE:01","name":"WH-1000XM4 Headset","connected":true},{"mac":"AA:BB:CC:DD:EE:02","name":"MX Keys","connected":false}]}' ]
}

@test "bt list --json gives powered false when the controller is off" {
    use_bt bt-show-off.txt bt-paired.txt bt-info-yes.txt
    bt list --json
    [ "$status" -eq 0 ]
    [ "$(jq -c .powered <<<"$output")" = "false" ]
}

@test "bt list exits 1 when there is no controller" {
    use_bt bt-show-none.txt bt-paired.txt bt-info-yes.txt
    bt list
    [ "$status" -eq 1 ]
    [ "$stderr" = "no Bluetooth controller (No default controller available)" ]
}

@test "bt list exits 1 in the time limit when bluetoothctl does not answer" {
    make_fake bluetoothctl 'exec sleep 10'
    export AUSPEX_BT_TIMEOUT=1
    start=$SECONDS
    bt list
    [ "$status" -eq 1 ]
    [ "$stderr" = "bluetoothctl did not answer (is bluetooth.service running?)" ]
    ((SECONDS - start < 5))
}

@test "bt list exits 3 and names bluez-utils when bluetoothctl is missing" {
    AUSPEX_BLUETOOTHCTL=/nonexistent bt list
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"bluez-utils"* ]]
}

@test "bt list with an extra argument prints the usage and exits 2" {
    bt list extra
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"usage: auspex bt list [--json]"* ]]
}

@test "bt connect by part of the name calls connect with the MAC" {
    bt connect headset
    [ "$status" -eq 0 ]
    [ "$output" = "connected WH-1000XM4 Headset (AA:BB:CC:DD:EE:01)" ]
    fake_calls bluetoothctl | grep -qx "connect AA:BB:CC:DD:EE:01"
    fake_calls bluetoothctl | grep -qx "info AA:BB:CC:DD:EE:01"
}

@test "bt connect matches a lower-case MAC and prints the device object with --json" {
    bt connect aa:bb:cc:dd:ee:02 --json
    [ "$status" -eq 0 ]
    [ "$output" = '{"mac":"AA:BB:CC:DD:EE:02","name":"MX Keys","connected":true}' ]
    fake_calls bluetoothctl | grep -qx "connect AA:BB:CC:DD:EE:02"
}

@test "bt connect exits 1 when info shows Connected: no although connect exits 0" {
    use_bt bt-show.txt bt-paired.txt bt-info-no.txt
    bt connect headset
    [ "$status" -eq 1 ]
    [ "$stderr" = "could not connect WH-1000XM4 Headset (AA:BB:CC:DD:EE:01)" ]
}

@test "bt connect gives the bluetoothctl failure line as the reason" {
    use_bt bt-show.txt bt-paired.txt bt-info-no.txt \
        "echo 'Failed to connect: org.bluez.Error.Failed br-connection-page-timeout'; exit 1"
    bt connect headset
    [ "$status" -eq 1 ]
    [ "$stderr" = "could not connect WH-1000XM4 Headset (AA:BB:CC:DD:EE:01): Failed to connect: org.bluez.Error.Failed br-connection-page-timeout" ]
}

@test "bt connect trusts info and not the exit status of connect" {
    use_bt bt-show.txt bt-paired.txt bt-info-yes.txt "exit 1"
    bt connect headset
    [ "$status" -eq 0 ]
    [ "$output" = "connected WH-1000XM4 Headset (AA:BB:CC:DD:EE:01)" ]
}

@test "bt connect with 2 name matches exits 5 and gives the candidates" {
    use_bt bt-show.txt bt-paired-two-keys.txt bt-info-yes.txt
    bt connect keys --json
    [ "$status" -eq 5 ]
    [ "$output" = '[{"mac":"AA:BB:CC:DD:EE:02","name":"MX Keys"},{"mac":"AA:BB:CC:DD:EE:03","name":"MX Keys Mini"}]' ]
    [[ "$stderr" == *"'keys' matches 2 items:"* ]]
    ! fake_calls bluetoothctl | grep -q "^connect"
}

@test "bt connect with no match exits 5" {
    bt connect speaker
    [ "$status" -eq 5 ]
    [ "$stderr" = "no match for 'speaker'" ]
}

@test "bt connect exits 1 when Bluetooth is off and does not power it on" {
    use_bt bt-show-off.txt bt-paired.txt bt-info-yes.txt
    bt connect headset
    [ "$status" -eq 1 ]
    [ "$stderr" = "Bluetooth is off" ]
    ! fake_calls bluetoothctl | grep -q "^power\|^connect"
}

@test "bt connect exits 3 when bluetoothctl is missing" {
    AUSPEX_BLUETOOTHCTL=/nonexistent bt connect headset
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"bluez-utils"* ]]
}

@test "bt connect with no selector prints the usage and exits 2" {
    bt connect
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"usage: auspex bt connect <mac>|<name> [--json]"* ]]
}

@test "bt disconnect matches only connected devices and checks info" {
    use_bt bt-show.txt bt-paired.txt bt-info-no.txt
    bt disconnect headset
    [ "$status" -eq 0 ]
    [ "$output" = "disconnected WH-1000XM4 Headset (AA:BB:CC:DD:EE:01)" ]
    fake_calls bluetoothctl | grep -qx "disconnect AA:BB:CC:DD:EE:01"
}

@test "bt disconnect exits 1 when info still shows Connected: yes" {
    bt disconnect headset --json
    [ "$status" -eq 1 ]
    [ "$stderr" = "could not disconnect WH-1000XM4 Headset (AA:BB:CC:DD:EE:01)" ]
}

@test "bt disconnect of a paired device that is not connected exits 5" {
    bt disconnect keys
    [ "$status" -eq 5 ]
    [ "$stderr" = "no match for 'keys'" ]
    ! fake_calls bluetoothctl | grep -q "^disconnect"
}

@test "bt connect --help prints the usage and exits 0" {
    bt connect --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"auspex bt connect"* ]]
}
