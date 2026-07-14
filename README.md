# claude

Utilities for my Claude Code setup.

## speak.sh

A Claude Code **Stop hook** that reads each finished response aloud using macOS `say`.

- Parses the hook JSON on stdin to find the session transcript
- Extracts the last assistant message's text (via `jq`)
- Strips markdown (headers, bold/italic, inline code, links, bullets, tables) and replaces fenced code blocks with "Code block omitted."
- Kills any still-running speech, then speaks in the background so the hook never blocks

Wired up in `~/.claude/settings.json`:

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "$HOME/claude/speak.sh",
            "timeout": 10,
            "statusMessage": "Speaking response..."
          }
        ]
      }
    ]
  }
}
```

## Turning it on and off

The `speak` script flips a flag file (`~/claude/.speak-off`) that `speak.sh` checks before speaking — no settings changes or restarts needed, takes effect on the next response:

```sh
~/claude/speak off      # mute (also stops any speech in progress)
~/claude/speak on       # unmute
~/claude/speak          # toggle
~/claude/speak status   # show current state
```

Inside a Claude Code session, use the `/speak` slash command (shows in the `/` menu):

```
/speak          # toggle
/speak off      # mute
/speak on       # unmute
/speak status   # show current state
```

The command lives at `commands/speak.md` in this repo and is installed to `~/.claude/commands/speak.md`. You can also run the script directly with `! ~/claude/speak off`. To remove the hook entirely, run `/hooks` in Claude Code or delete the `Stop` entry from settings.

Tweaks:

- Voice: change the `say` line to `say -v Samantha` (list voices with `say -v '?'`)
- Speed: `say -r 220` (words per minute, default ~175)
