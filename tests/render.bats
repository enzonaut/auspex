#!/usr/bin/env bats

load test_helper

FIX="$AUSPEX_REPO/tests/fixtures/render"

setup() {
    auspex_test_setup
    source "$AUSPEX_REPO/lib/render.sh"
    PAL="$FIX/palette.toml"
}

teardown() {
    auspex_test_teardown
}

tpl() {
    printf '%s' "$1" >"$TEST_TMP/t.tpl"
}

@test "render replaces keys and applies the filters bare, rgba:ff and dec" {
    auspex_render "$PAL" "$FIX/all.tpl" "$TEST_TMP/out/all"
    cmp "$TEST_TMP/out/all" "$FIX/all.expected"
}

@test "render gives the same bytes for the same input and reads no environment value" {
    auspex_render "$PAL" "$FIX/all.tpl" "$TEST_TMP/a"
    HOME=/elsewhere LANG=tr_TR.UTF-8 bronze=nope auspex_render "$PAL" "$FIX/all.tpl" "$TEST_TMP/b"
    cmp "$TEST_TMP/a" "$TEST_TMP/b"
}

@test "render keeps a missing final newline and empty lines" {
    tpl $'a\n\n{{ radius }}'
    auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$(od -An -c "$TEST_TMP/o" | tr -d ' \n')" = 'a\n\n0' ]
}

@test "render keeps the mode of the template" {
    tpl '#!/bin/sh'
    chmod 755 "$TEST_TMP/t.tpl"
    auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ -x "$TEST_TMP/o" ]
}

@test "render stops on an unknown key with the path and line number" {
    tpl $'ok\n{{ nope }}\n'
    run auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$TEST_TMP/t.tpl:2: unknown key nope"* ]]
    [ ! -e "$TEST_TMP/o" ]
}

@test "render stops on an unknown filter" {
    tpl '{{ bronze | upper }}'
    run auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"t.tpl:1: unknown filter upper"* ]]
}

@test "render stops on a color filter on a text value" {
    tpl $'\n\n{{ font_body | dec }}'
    run auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"t.tpl:3: filter dec needs a color, but font_body is text"* ]]
}

@test "render stops on a leftover {{" {
    tpl $'a\nb {{ bronze\n'
    run auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"t.tpl:2: leftover {{"* ]]
}

@test "render stops when a value puts {{ in the output" {
    printf 'x = "{{ y }}"\n' >"$TEST_TMP/p.toml"
    tpl '{{ x }}'
    run auspex_render "$TEST_TMP/p.toml" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"t.tpl:1: leftover {{"* ]]
}

@test "render stops on a bad palette line with the palette path and line number" {
    local bad
    for bad in 'Bronze = "#C9A05A"' 'bronze = #C9A05A' 'bronze: "#C9A05A"' '[table]' 'x = "a" # note'; do
        printf '# c\n%s\n' "$bad" >"$TEST_TMP/p.toml"
        tpl 'x'
        run auspex_render "$TEST_TMP/p.toml" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
        [ "$status" -eq 1 ]
        [[ "$output" == *"p.toml:2: bad palette line"* ]]
    done
}

@test "render stops on a key that occurs 2 times" {
    printf 'a = "1"\na = "2"\n' >"$TEST_TMP/p.toml"
    tpl 'x'
    run auspex_render "$TEST_TMP/p.toml" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [[ "$output" == *"p.toml:2: key a occurs 2 times"* ]]
}

@test "a failed render keeps the earlier output file" {
    printf 'old\n' >"$TEST_TMP/o"
    tpl '{{ nope }}'
    run auspex_render "$PAL" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    [ "$status" -eq 1 ]
    [ "$(cat "$TEST_TMP/o")" = old ]
    [ -z "$(find "$TEST_TMP" -name '.render.*')" ]
}

@test "the AVGVR palette parses and has every key of the design record and the herdr map" {
    local key
    : >"$TEST_TMP/t.tpl"
    while IFS= read -r key; do
        printf '{{ %s }}\n' "$key" >>"$TEST_TMP/t.tpl"
    done < <(sed -n 's/^\([a-z][a-z0-9_]*\) = .*/\1/p' "$AUSPEX_REPO/design/directions/c/colors.toml")
    for key in color0 color7 color8 color15 bg bg_dark bg_darker surface text text_muted text_faint text_bright \
        font_display font_body font_data border_width radius motion_ms; do
        printf '{{ %s }}\n' "$key" >>"$TEST_TMP/t.tpl"
    done
    auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$TEST_TMP/t.tpl" "$TEST_TMP/o"
    while IFS= read -r line; do
        key="${line%% = *}"
        printf '{{ %s }}' "$key" >"$TEST_TMP/k.tpl"
        auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$TEST_TMP/k.tpl" "$TEST_TMP/k"
        [ "\"$(cat "$TEST_TMP/k")\"" = "${line#* = }" ]
    done < <(grep '^[a-z]' "$AUSPEX_REPO/design/directions/c/colors.toml")
    [ "$(cat "$AUSPEX_REPO/themes/current")" = avgvr ]
}

@test "hyprlock.conf renders with the SDDM backdrop, a 12-hour clock and no hex" {
    local out="$TEST_TMP/hyprlock.conf"
    auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl" "$out"
    grep -q '^    path = /usr/share/sddm/themes/avgvr/backdrop.png$' "$out"
    grep -q 'date .*%-I:%M %p' "$out"
    grep -q 'path = ~/.config/hypr/lock-rail.png$' "$out"
    ! grep -q '{{' "$out"
    ! grep -v '^#' "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl" | grep -qE '#[0-9A-Fa-f]{3,8}'
}

@test "hyprlock ignores an empty Enter and keeps the fail text up" {
    local out="$TEST_TMP/hyprlock.conf"
    auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl" "$out"
    awk '/^general \{/,/^\}/' "$out" >"$TEST_TMP/general"
    grep -q '^    ignore_empty_input = true$' "$TEST_TMP/general"
    grep -qE '^    fail_timeout = [0-9]+$' "$TEST_TMP/general"
    [ "$(sed -n 's/^    fail_timeout = //p' "$TEST_TMP/general")" -ge 5000 ]
}

@test "hyprlock input-field shows the PAM check and the PAM fail reason" {
    local out="$TEST_TMP/hyprlock.conf"
    auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl" "$out"
    awk '/^input-field \{/,/^\}/' "$out" >"$TEST_TMP/field"
    inner="$(sed -n 's/^    inner_color = //p' "$TEST_TMP/field")"
    check="$(sed -n 's/^    check_color = //p' "$TEST_TMP/field")"
    [ -n "$check" ]
    [ "$check" != "$inner" ]
    grep -q '^    swap_font_color = true$' "$TEST_TMP/field"
    grep -qE '^    check_text = .*[A-Z]' "$TEST_TMP/field"
    grep -qE '^    placeholder_text = .*[A-Z]' "$TEST_TMP/field"
    ! grep -E '^    [a-z_]+_text = ' "$TEST_TMP/field" | grep -q '#'
    grep -q '^    fail_text = .*\$FAIL' "$TEST_TMP/field"
    grep -q '^    fail_text = .*\$ATTEMPTS' "$TEST_TMP/field"
    grep -qE '^    capslock_color = rgb\(' "$TEST_TMP/field"
    grep -qE '^    numlock_color = rgb\(' "$TEST_TMP/field"
}

@test "hyprlock draws the band shapes and rails below the labels and the input-field" {
    local out="$TEST_TMP/hyprlock.conf"
    auspex_render "$AUSPEX_REPO/themes/avgvr/colors.toml" "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl" "$out"
    gold="$(sed -n 's/^gold = "#\(.*\)"$/\1/p' "$AUSPEX_REPO/themes/avgvr/colors.toml")"
    # 1 line per widget: type, zindex, color. hyprlock sorts by zindex with an
    # unstable sort, so each widget must set its own zindex.
    awk '/^[a-z-]+ \{$/ { t = $1; z = "none"; c = "" }
         /^    zindex = / { z = $3 }
         /^    color = / { c = $3 }
         /^\}$/ && t != "general" { print t, z, c }' "$out" >"$TEST_TMP/widgets"
    [ "$(grep -c ' none ' "$TEST_TMP/widgets")" -eq 0 ]
    [ "$(grep -c '^label ' "$TEST_TMP/widgets")" -ge 7 ]
    [ "$(grep -c '^input-field ' "$TEST_TMP/widgets")" -eq 1 ]
    [ "$(grep -ci "^shape [0-9-]* rgb($gold)$" "$TEST_TMP/widgets")" -eq 1 ]
    top_low="$(grep -iv "^shape [0-9-]* rgb($gold)$" "$TEST_TMP/widgets" | awk '$1 == "shape" || $1 == "image" { print $2 }' | sort -n | tail -1)"
    field="$(awk '$1 == "input-field" { print $2 }' "$TEST_TMP/widgets")"
    gold_line="$(grep -i "^shape [0-9-]* rgb($gold)$" "$TEST_TMP/widgets" | awk '{ print $2 }')"
    label_low="$(awk '$1 == "label" { print $2 }' "$TEST_TMP/widgets" | sort -n | head -1)"
    [ "$top_low" -lt "$field" ]
    [ "$top_low" -lt "$label_low" ]
    [ "$gold_line" -gt "$field" ]
    [ "$gold_line" -lt "$label_low" ]
}

@test "hyprlock shows the numlock state next to the caps state" {
    grep -q 'numlock/brightness' "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl"
    grep -q 'capslock/brightness' "$AUSPEX_REPO/templates/hypr/hyprlock.conf.tpl"
}
