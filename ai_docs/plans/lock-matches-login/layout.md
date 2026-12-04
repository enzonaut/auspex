# SDDM login layout and the hyprlock map

Source: `themes/avgvr/sddm/Main.qml`. The theme scales by height: `u = height / 2160`, `d = 1.5u`.
All values below are px on the operator monitor (DP-2, 5120x2160, scale 1). There, u = 1 and d = 1.5.
Top is the distance from the top of the screen. Hyprlock uses `valign = top`, so `position` y = -top.

hyprlock `font_size` is in points. Pango renders at 96 DPI, so font_size = px x 0.75.
Pango `letter_spacing` is in 1/1024 pt: px x 0.75 x 1024.

## Elements

| SDDM element | Left | Top | Size | Font, color, text | hyprlock widget |
|---|---|---|---|---|---|
| Backdrop image | 0 | 0 | full screen, crop | backdrop.png | background, path = /usr/share/sddm/themes/avgvr/backdrop.png |
| Mark image | 144 | 96 | 114x114 | mark.png | image, size 114 |
| "AVSPEX" | 285 | ~116 | 36 px | font_display, bronze, spacing 12% (4.32 px) | label, font_size 27, letter_spacing 3318 |
| "LEG · XIV · AVGVR" | 285 | ~161 | 24 px | font_display, text_faint, spacing 12% | label, font_size 18, letter_spacing 2212 |
| "[ host NAME ]" | right margin 144 | 129 | 25.5 px | font_data, text_muted | label, halign right, cmd uname -n |
| Top rail | 0 | 1440 | full width x 43.5 | 4.5 px bronze_dark line at top, surface blocks 42x27 at top 1452, pitch 66 | image, generated lock-rail.png (7680x44) |
| Band | 0 | 1484 | full width x 174 | bg_darker | shape 100% x 174 |
| Band edge lines | 0 | 1484, 1653 | full width x 4.5 | bronze | 2 shapes, height 5 |
| Band inner strips | 0 | 1488.5, 1644.5 | full width x 9 | bg_dark | 2 shapes, height 9 |
| "OPERATOR" | 240 | ~1512 | 24 px | font_display, text_faint, spacing 12% | label, font_size 18 |
| User name | 240 | ~1551 | 45 px, 720 wide | font_body Medium, text, last user | label `$USER`, font_size 34, weight 500 |
| User underline | 240 | ~1625 | 720x4.5 | border (gold when focused) | shape 720x5, border |
| Password field | 1080 | 1511 | 960x120 | bg_dark, text 45 px font_body, left margin 36 | input-field 960x120, inner bg_dark |
| "PASSWORD" label | right edge 2004 | centered in band (1571) | 24 px | font_display, text_faint, spacing 12% | label, halign left x ~1844, valign center y -491 |
| Password underline | 1080 | 1626.5 | 960x4.5 | gold when focused, else border | shape 960x5, gold (the field always has focus in hyprlock) |
| Session selector | 2160 | in band | | font_body 33 px, porphyry chips | omitted |
| Clock | right margin 240 | centered in band (1571) | 84 px | font_display, gold, spacing 6%, `h:mm AP` | label, halign right, valign center y -491, cmd date `%-I:%M %p` |
| Under rail | 0 | 1662 | full width x 43.5 | surface blocks at top 1662, bronze_dark line at 1701 | image, generated lock-rail-under.png |
| "LOGIN FAILED" | 240 | 1751 | 27 px | font_display, accent, shown after a fail | input-field fail_text, fail_color accent |
| "[ CAPS ]" | 240 | 1751 | 27 px | font_data, text_muted, shown when caps lock is on | label, cmd reads /sys/class/leds/*::capslock |
| "[ REBOOT ]", "[ POWEROFF ]" | right margin 144 | 1751 | 27 px | font_data, text_muted | omitted |

## Elements that hyprlock cannot reproduce

1. Session selector: hyprlock unlocks the running session. There is no session to choose.
2. Reboot and poweroff labels: hyprlock widgets cannot run an action on click or key.
3. Focus colors: the hyprlock input-field always has focus, so the password underline is always gold and the user underline is always border.
4. "LOGIN FAILED" place: hyprlock shows the fail text in the input-field, not in the row under the band.
5. Password dots: hyprlock draws dots, not Jost bullet glyphs, and its left padding is not configurable.
6. Text tops: hyprlock places a label by its box. The tops above marked ~ are estimates from font line heights.
7. Positions are px for a 2160 px high screen. The SDDM theme scales with the screen height. hyprlock cannot compute positions from the height. The rail PNGs are 7680 px wide and start at x = 0, so they fit any monitor up to 7680 px wide.
