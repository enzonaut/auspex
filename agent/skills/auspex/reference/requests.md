# Requests

Plain requests and the command or file that answers them. Run the command
with `--json` when you need to parse the output.

| Request | Answer |
|---|---|
| What audio outputs do I have? | `auspex audio list` |
| Play sound through my headphones | `auspex audio output` |
| Switch the sound to the speakers | `auspex audio output` |
| Turn the volume down | `auspex audio volume` |
| Set the volume to 30 percent | `auspex audio volume` |
| Mute the sound | `auspex audio mute` |
| Am I online? | `auspex net state` |
| Which Wi-Fi networks can I see? | `auspex net wifi` |
| Is my headset connected? | `auspex bt list` |
| Connect my headphones | `auspex bt connect` |
| Disconnect the controller | `auspex bt disconnect` |
| What monitors do I have? | `auspex display list` |
| What refresh rate is my monitor at? | `auspex display list` |
| What windows are open? | `auspex window list` |
| Bring Firefox to the front | `auspex window focus` |
| Move Discord to workspace 3 | `auspex window move` |
| What is using all my RAM? | `auspex proc top` |
| Why is my CPU busy? | `auspex proc top` |
| Look at my screen | `auspex look` |
| What does this window show? | `auspex look` |
| What is this machine? | `auspex facts` |
| What did auspex change last? | `auspex status` |
| Undo the last desktop change | `auspex undo` |
| Is the desktop healthy? | `auspex heal` |
| Why did my desktop break? | `auspex heal` |
| Make the gaps smaller | `config/hypr/hyprland.lua` |
| Add a hotkey | `config/hypr/hyprland.lua` |
| Update the keys list after a key change | `auspex keys` |
| Change the agent window key | `config/agent-keys.conf` |
| What commands does auspex have? | `auspex commands` |
