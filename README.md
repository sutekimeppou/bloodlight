# Bloodlight

**The macOS launcher that bleeds**, written in [Blood](https://github.com/anomalyco/blood). Type, and blood runs from the app's name to the moon. Hit return, and you're there.

## Install

```sh
brew install --cask sutekimeppou/tap/bloodlight
```

Bloodlight is ad-hoc signed but not notarized by Apple, so Gatekeeper blocks the first launch. Approve it in **System Settings > Privacy & Security > Open Anyway**.

## Make it yours

Everything is optional. Save this as `~/.config/bloodlight/config.json`, or put overrides in `config.local.json` beside it, and changes apply the next time you open Bloodlight:

```json
{
  "start_at_login": true,

  "quicklinks": [
    { "id": "github", "name": "GitHub", "url": "https://github.com" }
  ],

  "fallbacks": [
    { "name": "Ask Claude", "url": "claude://claude.ai/new?q={query}" },
    { "name": "Search Google", "url": "https://www.google.com/search?q={query}" }
  ],

  "apps": [
    { "id": "safari", "bundle_id": "com.apple.Safari" }
  ],

  "hotkeys": {
    "option+shift+space": { "action": "toggle_launcher" },
    "ctrl+option+s": { "action": "launch", "id": "safari" },
    "ctrl+option+g": { "action": "launch", "id": "github" }
  }
}
```

## License

[MIT](LICENSE). [OpenMono Kinky](https://github.com/anomalyco/openmono) under [OFL 1.1](packaging/fonts/OFL.txt).
