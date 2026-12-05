hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")
hl.env("GSK_RENDERER", "ngl")
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("HYPRCURSOR_SIZE", "24")

hl.monitor({ output = "DP-2", mode = "5120x2160@165", position = "0x0", scale = 1 })

hl.config({
  general = { allow_tearing = false },
  input = {
    kb_layout = "us",
    kb_model = "pc105+inet",
    kb_options = "terminate:ctrl_alt_bksp",
  },
  misc = {
    vrr = 0,
    key_press_enables_dpms = true,
    mouse_move_enables_dpms = true,
  },
})

local herdr_start_check

hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE")
  hl.exec_cmd("/usr/lib/pam_kwallet_init")
  hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme Bibata-Modern-Classic")
  hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size 24")
  hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
  hl.exec_cmd("hyprpaper")
  hl.exec_cmd("waybar")
  hl.exec_cmd("mako")
  hl.exec_cmd("hypridle")
  hl.exec_cmd("systemctl --user start hyprpolkitagent")
  hl.exec_cmd("nm-applet --indicator")
  hl.exec_cmd("blueman-applet")
  hl.exec_cmd("notify-send -a auspex -t 4000 'Starting herdr' 'SUPER+/ shows all keys. SUPER+Return goes home.'")
  hl.exec_cmd("systemctl --user daemon-reload; systemctl --user reset-failed herdr-desktop.service; systemctl --user start herdr-desktop.service")
  herdr_start_check = hl.timer(function()
    if #hl.get_windows({ class = "herdr-app" }) == 0 then
      hl.exec_cmd("notify-send -u critical 'herdr did not start' 'Press SUPER+Return to try again. Logs: journalctl --user -u herdr-desktop'")
    end
  end, { timeout = 15000, type = "oneshot" })
end)

hl.on("hyprland.shutdown", function()
  hl.exec_cmd("systemctl --user stop herdr-desktop.service")
end)

-- This must stay before the first dofile, so that a failed dofile does not stop it.
hl.on("config.reloaded", function()
  hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/auspex heal kick hypr-reload")
end)

-- key: SUPER + Return | Go home to herdr
hl.bind("SUPER + Return", function()
  hl.dispatch(hl.dsp.focus({ workspace = "1" }))
  if #hl.get_windows({ class = "herdr-app" }) == 0 then
    hl.exec_cmd("systemctl --user reset-failed herdr-desktop.service; systemctl --user start herdr-desktop.service")
  end
end)
-- key: SUPER + / | Show all keys
hl.bind("SUPER + slash", hl.dsp.exec_cmd("pidof fuzzel || fuzzel --dmenu --prompt 'Keys  ' --width 60 --lines 20 < ~/.config/hypr/keys.txt"))
-- key: SUPER + Space | Open an app (launcher)
hl.bind("SUPER + Space", hl.dsp.exec_cmd("fuzzel"))
-- key: SUPER + Q | Close the window (not herdr)
hl.bind("SUPER + Q", function()
  local w = hl.get_active_window()
  if w and w.class == "herdr-app" then
    hl.exec_cmd("notify-send -a auspex -t 2500 'herdr stays open' 'Close a tab inside herdr. SUPER+/ shows all keys.'")
    return
  end
  hl.dispatch(hl.dsp.window.close())
end)
-- key: SUPER + F | Make the window fullscreen
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
-- key: SUPER + V | Float or tile the window
hl.bind("SUPER + V", hl.dsp.window.float({ action = "toggle" }))
local directions = {
  Left = "left", Right = "right", Up = "up", Down = "down",
  H = "left", L = "right", K = "up", J = "down",
}
-- key: SUPER + Arrows, HJKL | Focus the window in that direction
for key, dir in pairs(directions) do
  hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = dir }))
end
local move_step = {
  left = { -100, 0 }, right = { 100, 0 }, up = { 0, -100 }, down = { 0, 100 },
}
local function move_or_swap(dir)
  local w = hl.get_active_window()
  if w and w.floating then
    local step = move_step[dir]
    hl.dispatch(hl.dsp.window.move({ x = step[1], y = step[2], relative = true }))
  else
    hl.dispatch(hl.dsp.window.swap({ direction = dir }))
  end
end
-- key: SUPER + SHIFT + Arrows, HJKL | Move floating or swap tiled window
for key, dir in pairs(directions) do
  hl.bind("SUPER + SHIFT + " .. key, function() move_or_swap(dir) end)
end
-- key: SUPER + Left drag | Move the window with the mouse
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
-- key: SUPER + Right drag | Resize the window with the mouse
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- key: SUPER + 1..9 | Go to workspace 1 to 9
for i = 1, 9 do
  hl.bind("SUPER + " .. i, hl.dsp.focus({ workspace = tostring(i) }))
end
-- key: SUPER + SHIFT + 1..9 | Move window to workspace 1 to 9
for i = 1, 9 do
  hl.bind("SUPER + SHIFT + " .. i, hl.dsp.window.move({ workspace = tostring(i), follow = false }))
end
-- key: Print | Take a screenshot of an area to edit
hl.bind("Print", hl.dsp.exec_cmd('grim -g "$(slurp)" - | satty -f -'))
-- key: SHIFT + Print | Copy a screenshot of an area
hl.bind("SHIFT + Print", hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy'))
-- key: SUPER + Escape | Lock the screen
hl.bind("SUPER + Escape", hl.dsp.exec_cmd("pidof hyprlock || hyprlock"))
-- key: SUPER + SHIFT + E | Exit Hyprland
hl.bind("SUPER + SHIFT + E", function()
  hl.exec_cmd("systemctl --user stop herdr-desktop.service")
  hl.dispatch(hl.dsp.exit())
end)

-- key: Media keys | Volume, mute, play, brightness
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })

local config_dir = (debug.getinfo(1, "S").source:match("^@(.*/)"))
  or ((os.getenv("HOME") or "") .. "/.config/hypr/")
dofile(config_dir .. "agent-binds.lua")

local equator = dofile(config_dir .. "equator.lua")
hl.layout.register("equator", {
  recalculate = function(ctx)
    local boxes = equator.boxes(#ctx.targets, ctx.area)
    for i, target in ipairs(ctx.targets) do
      target:place(boxes[i])
    end
  end,
})
-- Hyprland names a registered Lua layout "lua:<name>". A bare name is unknown and gives dwindle.
hl.config({ general = { layout = "lua:equator" } })

local load_theme = loadfile(config_dir .. "theme.lua")
local theme = load_theme and load_theme()
if theme then
  hl.config(theme.config)
  hl.curve(theme.curve.name, { type = "bezier", points = theme.curve.points })
  hl.animation({ leaf = "global", enabled = true, speed = theme.animation_speed, bezier = theme.curve.name })
end

-- Window rules (spec 9.5). The last matching rule wins, so each program
-- first floats all its windows, then tiles its main window.
hl.window_rule({ match = { class = "^herdr-app$" }, tile = true, workspace = "1" })
-- Steam menus are untitled windows. Center only titled dialogs, so menus open under the mouse.
hl.window_rule({ match = { class = "^steam$" }, float = true })
hl.window_rule({ match = { class = "^steam$", title = "^.+$" }, float = true, center = true })
hl.window_rule({ match = { class = "^steam$", title = "^Steam$" }, tile = true })
hl.window_rule({ match = { class = "^steam_app_.*" }, idle_inhibit = "fullscreen" })
-- World of Tanks renders exclusive fullscreen. A tiled window stretches it and breaks hover.
hl.window_rule({ match = { class = "^steam_app_1407200$", title = "^WoT Client$" }, fullscreen = true })
hl.window_rule({ match = { class = "^battle\\.net\\.exe$" }, float = true, center = true, size = { 1400, 900 } })
hl.window_rule({ match = { class = "^battle\\.net\\.exe$", title = "^Battle\\.net$" }, tile = true })
hl.window_rule({ match = { title = "^(Battle\\.net Login|Blizzard Battle\\.net)$" }, float = true, center = true })
hl.window_rule({ match = { class = "^net\\.lutris\\.Lutris$" }, float = true })
hl.window_rule({ match = { class = "^net\\.lutris\\.Lutris$", title = "^Lutris$" }, tile = true })
hl.window_rule({ match = { class = "^heroic$" }, float = true })
hl.window_rule({ match = { class = "^heroic$", title = "^Heroic Games Launcher$" }, tile = true })
hl.window_rule({ match = { class = "^net\\.davidotek\\.pupgui2$" }, float = true })
hl.window_rule({ match = { class = "^gamescope$" }, fullscreen = true, idle_inhibit = "always" })
hl.window_rule({ match = { fullscreen = true }, idle_inhibit = "fullscreen" })
hl.window_rule({ match = { title = "^(Open File|Save File).*" }, float = true, center = true, size = { "monitor_w * 0.5", "monitor_h * 0.5" } })
hl.window_rule({ match = { class = "^xdg-desktop-portal-.*" }, float = true, center = true, size = { "monitor_w * 0.5", "monitor_h * 0.5" } })
hl.window_rule({ match = { class = "^(org\\.pulseaudio\\.pavucontrol|pavucontrol|blueman-manager|\\.blueman-manager-wrapped|nm-connection-editor)$" }, float = true })

hl.workspace_rule({ workspace = "1", persistent = true })
hl.workspace_rule({
  workspace = "r[1-1]w[tv1]",
  gaps_in = 0, gaps_out = 0,
  border_size = 0, no_rounding = true, no_shadow = true,
})

