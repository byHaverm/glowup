# Edge Glow

Car-style ambient light around the edges of your Mac screen. A soft neon line glows all the way
around, a bright comet chases over it, and a halo hugs the camera notch. It can also show what
your AI coding agent is doing: purple while it thinks, amber when it waits for you, green when
it is done.

- Lightweight: about 16 MB of memory, no Dock icon, clicks pass straight through the light.
- Lives in the menu bar (the sparkles icon).
- Built from source on your Mac, with no extra libraries.

## Install

You need macOS 12 or later, [Homebrew](https://brew.sh) and Apple's command line tools
(`xcode-select --install`).

```bash
brew install USERNAME/tap/edge-glow
brew services start edge-glow      # start now and at every login
```

To stop it: `brew services stop edge-glow`. To remove it: `brew uninstall edge-glow`.

### From source

```bash
git clone https://github.com/USERNAME/edge-glow.git
cd edge-glow
./glow.sh start      # builds on first run, then starts
./glow.sh stop
```

## The menu

Click the sparkles icon in the menu bar.

| Item | What it does |
|---|---|
| Glow on | Turns the light on or off |
| Always glow | A still ring at full brightness: nothing moves |
| Theme | Neon, Aurora, Sunset, Ice, or Match wallpaper (colors taken from your wallpaper) |
| Layout | Ring and notch halo, ring only, or notch halo only |
| Speed | Calm, normal or fast comet |
| Replay welcome | Plays the opening sweep from the notch again |
| Preview status | Shows each agent status once |

Your choices are remembered between runs.

## Agent status lights

Any script or agent can set the status:

```bash
notifyutil -p com.edgeglow.status.thinking   # purple, comet runs faster
notifyutil -p com.edgeglow.status.waiting    # amber, comet slows down
notifyutil -p com.edgeglow.status.done       # green sweep
notifyutil -p com.edgeglow.status.error      # red flashes
notifyutil -p com.edgeglow.status.idle       # back to normal
```

Done and error go back to normal after a few seconds. Thinking and waiting stay until the next
status, or 15 minutes without one.

### Claude Code

Add the hooks from [claude-hooks.json](claude-hooks.json) to the `hooks` section of your
`~/.claude/settings.json` (merge them with any hooks you already have). The light then turns
purple while Claude works, amber when it asks for permission, and green when it finishes.

With Homebrew the file is also at `$(brew --prefix)/share/edge-glow/claude-hooks.json`.

## Tuning

The look (comet length, line width, glow width, brightness, frame rate) is set at the top of
[Sources/Prefs.swift](Sources/Prefs.swift). Change a value, then run `./glow.sh restart`.

## License

[MIT](LICENSE)
