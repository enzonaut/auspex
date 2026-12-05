# shellcheck shell=bash
# shellcheck disable=SC2016 # The $ names in the single quotes are jq variables.
# Helpers for the auspex audio commands. Source it after lib/common.sh and
# lib/desktop.sh, and call desktop_init first.
#
# The sinks come from pw-dump. The default sink is the "default.audio.sink"
# entry of the "default" metadata object. The volumes come from
# "wpctl get-volume", one call for each sink.

# AUDIO_VOL: a jq def that turns a "Volume: 0.20 [MUTED]" line into
# {volume: 20, muted: true}. A line in another form gives null values.
AUDIO_VOL='def vol:
    ([capture("Volume: (?<v>[0-9.]+)(?<m> \\[MUTED\\])?")] | first) as $c
    | if $c == null then {volume: null, muted: null}
      else {volume: (($c.v | tonumber) * 100 | round), muted: ($c.m != null)}
      end;'

AUDIO_SINKS='([.[] | select(.type == "PipeWire:Interface:Metadata"
        and .props."metadata.name" == "default")
    | .metadata[]? | select(.key == "default.audio.sink") | .value.name] | first) as $def
| [.[] | select(.info.props."media.class"? == "Audio/Sink")
    | {id,
       name: .info.props."node.name",
       description: (.info.props."node.description" // .info.props."node.name"),
       default: (.info.props."node.name" == $def)}]'

# audio_sinks: print a JSON array of the sinks with id, name, description,
# default, volume and muted.
audio_sinks() {
    local dump sinks id line vols=""
    dump="$(desktop_run pw-dump)" || exit $?
    sinks="$(desktop_jq -c "$AUDIO_SINKS" <<<"$dump")" || desktop_die 1 "pw-dump gave output that is not JSON"
    for id in $(desktop_jq -r '.[].id' <<<"$sinks"); do
        line="$(desktop_run wpctl get-volume "$id")" || exit $?
        vols+="$id"$'\t'"$line"$'\n'
    done
    desktop_jq -c --arg vols "$vols" "$AUDIO_VOL"'
        ($vols | split("\n") | map(select(length > 0) | split("\t")
            | {key: .[0], value: (.[1] | vol)}) | from_entries) as $v
        | map(. + $v[(.id | tostring)])' <<<"$sinks"
}

# audio_state: print {volume, muted} of the default sink.
audio_state() {
    local line
    line="$(desktop_run wpctl get-volume @DEFAULT_AUDIO_SINK@)" || exit $?
    desktop_jq -cn --arg l "$line" "$AUDIO_VOL"' $l | vol'
}

# audio_match <selector> <sinks json>: print the array of sinks that match.
# A number matches the id. Other text matches the node name exactly, and
# when no name matches, part of the description with any case.
audio_match() {
    desktop_jq -c --arg s "$1" '
        if ($s | test("^[0-9]+$")) then map(select(.id == ($s | tonumber)))
        else (map(select(.name == $s))) as $e
            | if ($e | length) > 0 then $e
              else map(select(.description | ascii_downcase
                  | contains($s | ascii_downcase)))
              end
        end' <<<"$2"
}
