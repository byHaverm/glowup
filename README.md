# GlowUp

Make your Mac glow. A soft neon line glows all the way around your screen, a bright comet chases
over it, and a halo hugs the camera notch. Pick a theme, a layout or a still glow from the menu
bar.

- Lightweight: about 13 MB of memory, no Dock icon, clicks pass straight through the light.
- Lives in the menu bar (the sparkles icon).
- Built from source on your Mac, with no extra libraries.

## Install

You need macOS 12 or later, [Homebrew](https://brew.sh) and Apple's command line tools
(`xcode-select --install`).

```bash
brew install byhaverm/tap/glowup
brew services start glowup      # start now and at every login
```

To stop it: `brew services stop glowup`. To remove it: `brew uninstall glowup`.

### From source

```bash
git clone https://github.com/byHaverm/glowup.git
cd glowup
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

Your choices are remembered between runs.

## Tuning

The look (comet length, line width, glow width, brightness, frame rate) is set at the top of
[Sources/Prefs.swift](Sources/Prefs.swift). Change a value, then run `./glow.sh restart`.

## License

[MIT](LICENSE)
