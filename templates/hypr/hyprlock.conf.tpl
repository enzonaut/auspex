# The lock screen copies the SDDM login screen (themes/avgvr/sddm/Main.qml).
# ai_docs/plans/lock-matches-login/layout.md maps each SDDM element to a widget.
# Positions are px for a 2160 px high monitor. font_size is in pt: px x 0.75.

# ai_docs/plans/lock-unlock-fix/diagnosis.md: hyprlock drops keys during the
# ~2 s PAM check, and an empty Enter counts as a faillock failure.
# ignore_empty_input stops that empty submit. fail_timeout keeps the PAM
# fail reason (for example the faillock lockout) up long enough to read.
general {
    ignore_empty_input = true
    fail_timeout = 8000
}

# ai_docs/plans/lock-band-visible/diagnosis.md: hyprlock 0.9.7 draws widgets
# in zindex order with an unstable sort. Widgets with the same zindex draw in
# any order. So each widget that overlaps another one has its own zindex:
#   -1 backdrop
#    0 band
#    1 band trims, user underline, mark, rail images
#    2 input-field
#    3 gold underline (it lies in the bottom 5 px of the input-field)
#    4 labels (PASSWORD lies inside the input-field)

background {
    monitor =
    path = /usr/share/sddm/themes/avgvr/backdrop.png
    color = rgb({{ bg_dark | bare }})
    blur_passes = 0
    zindex = -1
}

image {
    monitor =
    path = /usr/share/sddm/themes/avgvr/mark.png
    size = 114
    rounding = 0
    border_size = 0
    position = 144, -96
    halign = left
    valign = top
    zindex = 1
}

label {
    monitor =
    text = <span letter_spacing="3318">AVSPEX</span>
    color = rgb({{ bronze | bare }})
    font_family = {{ font_display }}
    font_size = 27
    position = 285, -116
    halign = left
    valign = top
    zindex = 4
}

label {
    monitor =
    text = <span letter_spacing="2212">LEG · XIV · AVGVR</span>
    color = rgb({{ text_faint | bare }})
    font_family = {{ font_display }}
    font_size = 18
    position = 285, -161
    halign = left
    valign = top
    zindex = 4
}

label {
    monitor =
    text = cmd[update:60000] uname -n | sed 's/.*/[ host & ]/'
    color = rgb({{ text_muted | bare }})
    font_family = {{ font_data }}
    font_size = 19
    position = -144, -129
    halign = right
    valign = top
    zindex = 4
}

image {
    monitor =
    path = ~/.config/hypr/lock-rail.png
    size = 44
    rounding = 0
    border_size = 0
    position = 0, -1440
    halign = left
    valign = top
    zindex = 1
}

shape {
    monitor =
    size = 100%, 174
    color = rgb({{ bg_darker | bare }})
    rounding = 0
    border_size = 0
    position = 0, -1484
    halign = left
    valign = top
    zindex = 0
}

shape {
    monitor =
    size = 100%, 5
    color = rgb({{ bronze | bare }})
    rounding = 0
    border_size = 0
    position = 0, -1484
    halign = left
    valign = top
    zindex = 1
}

shape {
    monitor =
    size = 100%, 9
    color = rgb({{ bg_dark | bare }})
    rounding = 0
    border_size = 0
    position = 0, -1489
    halign = left
    valign = top
    zindex = 1
}

shape {
    monitor =
    size = 100%, 9
    color = rgb({{ bg_dark | bare }})
    rounding = 0
    border_size = 0
    position = 0, -1644
    halign = left
    valign = top
    zindex = 1
}

shape {
    monitor =
    size = 100%, 5
    color = rgb({{ bronze | bare }})
    rounding = 0
    border_size = 0
    position = 0, -1653
    halign = left
    valign = top
    zindex = 1
}

label {
    monitor =
    text = <span letter_spacing="2212">OPERATOR</span>
    color = rgb({{ text_faint | bare }})
    font_family = {{ font_display }}
    font_size = 18
    position = 240, -1512
    halign = left
    valign = top
    zindex = 4
}

label {
    monitor =
    text = <span weight="500">$USER</span>
    color = rgb({{ text | bare }})
    font_family = {{ font_body }}
    font_size = 34
    position = 240, -1551
    halign = left
    valign = top
    zindex = 4
}

shape {
    monitor =
    size = 720, 5
    color = rgb({{ border | bare }})
    rounding = 0
    border_size = 0
    position = 240, -1625
    halign = left
    valign = top
    zindex = 1
}

input-field {
    monitor =
    size = 960, 120
    position = 1080, -1511
    halign = left
    valign = top
    zindex = 2
    outline_thickness = 0
    inner_color = rgb({{ bg_dark | bare }})
    outer_color = rgb({{ bg_dark | bare }})
    font_color = rgb({{ text | bare }})
    font_family = {{ font_body }}
    swap_font_color = true
    check_color = rgb({{ gold | bare }})
    check_text = CHECKING · WAIT
    fail_color = rgb({{ accent | bare }})
    fail_text = LOGIN FAILED · $FAIL · ATTEMPT $ATTEMPTS
    capslock_color = rgb({{ accent | bare }})
    numlock_color = rgb({{ text | bare }})
    # No color value here: hyprlang reads a "#" as the start of a comment.
    placeholder_text = <span alpha="50%">TYPE PASSWORD · ENTER</span>
    dots_size = 0.15
    dots_spacing = 0.6
    dots_center = false
    rounding = 0
    shadow_passes = 0
    fade_on_empty = false
}

label {
    monitor =
    text = <span letter_spacing="2212">PASSWORD</span>
    color = rgb({{ text_faint | bare }})
    font_family = {{ font_display }}
    font_size = 18
    position = 1844, -491
    halign = left
    valign = center
    zindex = 4
}

shape {
    monitor =
    size = 960, 5
    color = rgb({{ gold | bare }})
    rounding = 0
    border_size = 0
    position = 1080, -1626
    halign = left
    valign = top
    zindex = 3
}

label {
    monitor =
    text = cmd[update:1000] date +'<span letter_spacing="3871">%-I:%M %p</span>'
    color = rgb({{ gold | bare }})
    font_family = {{ font_display }}
    font_size = 63
    position = -240, -491
    halign = right
    valign = center
    zindex = 4
}

image {
    monitor =
    path = ~/.config/hypr/lock-rail-under.png
    size = 44
    rounding = 0
    border_size = 0
    position = 0, -1662
    halign = left
    valign = top
    zindex = 1
}

label {
    monitor =
    text = cmd[update:500] { grep -qs 1 /sys/class/leds/*::capslock/brightness && printf '[ CAPS ]  '; grep -qs 1 /sys/class/leds/*::numlock/brightness && printf '[ NUM ]'; true; }
    color = rgb({{ text_muted | bare }})
    font_family = {{ font_data }}
    font_size = 20
    position = 240, -1751
    halign = left
    valign = top
    zindex = 4
}
