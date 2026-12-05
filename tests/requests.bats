#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    REQUESTS="$AUSPEX/agent/skills/auspex/reference/requests.md"
    NAMES="$TEST_TMP/names"
    auspex commands --json | jq -r '.[].name' >"$NAMES"
}

teardown() {
    auspex_test_teardown
}

# Prints the table rows of a request map: the lines that start with "| "
# after the separator line.
rows() {
    awk '/^\|---/ { body = 1; next } body && /^\| / { print }' "$1"
}

# Prints the backticked spans of the Answer cell of 1 row, 1 per line.
answer_spans() {
    local cell
    cell="$(awk -F'|' '{ print $3 }' <<<"$1")"
    grep -o '`[^`]*`' <<<"$cell" | tr -d '`' || true
}

# Prints 1 error line for each row with a wrong Answer cell.
answer_errors() {
    local row spans count span
    while IFS= read -r row; do
        spans="$(answer_spans "$row")"
        count="$(grep -c . <<<"$spans" || true)"
        if [[ "$count" -ne 1 ]]; then
            printf 'not 1 span: %s\n' "$row"
            continue
        fi
        span="$spans"
        if [[ "$span" == *[\<\>]* ]]; then
            printf 'placeholder: %s\n' "$row"
        elif [[ "$span" == "auspex "* ]]; then
            grep -qxF "${span#auspex }" "$NAMES" || printf 'no command: %s\n' "$row"
        elif [[ ! -e "$AUSPEX/$span" ]]; then
            printf 'no path: %s\n' "$row"
        fi
    done < <(rows "$1")
}

@test "the request map has 25 rows or more" {
    run rows "$REQUESTS"
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -ge 25 ]
}

@test "each answer is 1 command name or 1 repo path" {
    run answer_errors "$REQUESTS"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "each desktop command has a row" {
    local name missing=()
    while IFS= read -r name; do
        case "${name%% *}" in
            audio | net | bt | display | window | proc | look) ;;
            *) continue ;;
        esac
        grep -q "| \`auspex $name\` |\$" <(rows "$REQUESTS") || missing+=("$name")
    done <"$NAMES"
    [ "${#missing[@]}" -eq 0 ] || { printf 'no row: %s\n' "${missing[@]}"; false; }
}

@test "the desktop command list has the 15 commands" {
    run grep -cE '^(audio|net|bt|display|window|proc|look)( |$)' "$NAMES"
    [ "$output" -eq 15 ]
}

@test "a row with 2 spans, a bad name or a missing path fails" {
    cat >"$TEST_TMP/bad.md" <<'EOF'
| Request | Answer |
|---|---|
| Two answers | `auspex audio list` or `auspex net state` |
| No answer | none |
| Bad name | `auspex audio louder` |
| Placeholder | `auspex window move <workspace>` |
| Missing path | `config/nope.lua` |
| Good path | `config/hypr/hyprland.lua` |
EOF
    run answer_errors "$TEST_TMP/bad.md"
    [ "${#lines[@]}" -eq 5 ]
    [[ "${lines[0]}" == "not 1 span: | Two answers"* ]]
    [[ "${lines[1]}" == "not 1 span: | No answer"* ]]
    [[ "${lines[2]}" == "no command: | Bad name"* ]]
    [[ "${lines[3]}" == "placeholder: | Placeholder"* ]]
    [[ "${lines[4]}" == "no path: | Missing path"* ]]
}
