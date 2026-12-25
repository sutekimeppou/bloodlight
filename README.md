<picture>
  <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: light)" srcset=".github/readme/title-light.png">
  <source media="(prefers-reduced-motion: reduce)" srcset=".github/readme/title-dark.png">
  <source media="(prefers-color-scheme: light)" srcset=".github/readme/title-light.webp">
  <img src=".github/readme/title-dark.webp" alt="Bloodlight: its name is typed on a torn red tag, and each letter lights more of a cratered moon rising behind it" width="100%">
</picture>

**The macOS launcher that bleeds**, written in [Blood](https://github.com/anomalyco/blood). Type, and blood runs from the app's name to the moon. Hit return, and you're there.

### <img src=".github/readme/install.png" alt="Install" height="48">

```sh
brew install --cask sutekimeppou/tap/bloodlight
```

Bloodlight is ad-hoc signed but not notarized by Apple, so Gatekeeper blocks the first launch. Approve it in **System Settings > Privacy & Security > Open Anyway**.

### <img src=".github/readme/make-it-yours.png" alt="Make it yours" height="48">

Add quicklinks, fallback searches and hotkeys in `~/.config/bloodlight/config.json`, or override it in `config.local.json`. Changes apply the next time you open Bloodlight.

<details>
<summary>Example config</summary>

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

</details>

### <img src=".github/readme/license.png" alt="License" height="48">

[MIT](LICENSE). [OpenMono Kinky](https://github.com/anomalyco/openmono) under [OFL 1.1](packaging/fonts/OFL.txt).
