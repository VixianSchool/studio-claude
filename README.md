# studio-claude

A Cursor-style AI chat panel **inside Roblox Studio**, powered by [Claude Code](https://claude.com/claude-code).

You chat in a dock widget in Studio; a tiny local bridge runs Claude Code in your game's repo; Claude edits your Luau files; [Rojo](https://rojo.space) live-syncs the changes back into Studio. No API key needed — it uses your existing Claude subscription through Claude Code.

```
┌─ Roblox Studio ──────────────┐
│ ┌─ Claude (dock widget) ───┐ │
│ │ You: add double jump     │ │
│ │ Claude: edited           │ │
│ │  src/client/Jump.luau ✓  │ │
│ └──────────────────────────┘ │
└──────┬───────────────────────┘
       │ HttpService (localhost:34875)
┌──────▼───────────────┐
│ bridge (node)        │
│  └─ claude -p …      │──edits──▶ your repo ──Rojo──▶ Studio
└──────────────────────┘
```

## Requirements

- [Claude Code](https://claude.com/claude-code) installed and logged in (Pro/Max/API — anything that runs `claude` in a terminal)
- [Node.js](https://nodejs.org)
- [Rojo](https://rojo.space) and a Rojo-managed game project (your Luau code lives in files on disk)
- Roblox Studio

## Install

1. Build the plugin into your local Plugins folder:

   ```sh
   # macOS
   rojo build plugin.project.json -o ~/Documents/Roblox/Plugins/ClaudeChat.rbxm
   # Windows
   rojo build plugin.project.json -o %LOCALAPPDATA%/Roblox/Plugins/ClaudeChat.rbxm
   ```

2. Start the bridge, pointed at your game repo:

   ```sh
   node bridge/server.js /path/to/your/game
   ```

3. In Studio: keep Rojo connected as usual, click the **Claude** toolbar button, and allow the plugin's HTTP requests to `127.0.0.1` when Studio asks.

Then just ask for things: *"add a double jump"*, *"make the coins spin"*, *"why does my leaderboard reset?"*

## How it works

- The plugin is a plain dock widget (`plugin/init.server.luau`) that POSTs your message to `http://127.0.0.1:34875` and polls for the result.
- The bridge (`bridge/server.js`, zero dependencies) runs `claude -p "<your message>" --continue --permission-mode acceptEdits` in your game repo. `--continue` keeps one ongoing conversation; the **New chat** button resets it.
- Claude reads/edits the files in your repo; Rojo syncs script changes into Studio live.

## Notes

- `--permission-mode acceptEdits` lets Claude edit files in your game repo without prompting. It runs with Claude Code's normal permission system for everything else. Scope the bridge at a repo you're comfortable with it editing.
- The bridge binds to `127.0.0.1` only — nothing is exposed to your network.
- One request runs at a time; long tasks can take a few minutes (the panel polls until done).
- Pairs well with a `CLAUDE.md` in your game repo describing your project layout, and with Studio's built-in MCP server if you want Claude to run playtests and read console output.

## License

MIT
