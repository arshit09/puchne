# Chrome Web Store listing

Everything to paste into the developer dashboard's **Store listing** tab, in the
order the dashboard asks for it. The images in this folder follow Google's
[listing guide](https://developer.chrome.com/docs/webstore/best-listing).

## Title

Comes from `name` in `manifest.json`:

```
Puchne - Ask Every AI at Once
```

## Summary

Comes from `description` in `manifest.json` (128 of 132 characters):

```
Send one prompt to ChatGPT, Claude, Gemini and other AI assistants at once, and compare their answers side by side. Open source.
```

## Description

Plain text. Paste everything between the lines.

---

Puchne sends one prompt to several AI assistants at the same time and shows their answers side by side, so you can compare them without copying the same question from tab to tab. It works with the AI sites you already use, in your own browser and with your own accounts. No API keys, no extra account.

How it works
1. Press Ctrl+Shift+X on any page, or click the Puchne icon.
2. Pick the AI tools you want and type your prompt once.
3. Read every answer in one tab, or let Puchne open each tool in a tab of its own.

Features
• Works with ChatGPT, Claude, Gemini, Copilot, DeepSeek, Perplexity, Grok and Google AI Mode
• Grid view: every answer in one tab, with cells you can enlarge, close and reopen
• New tabs mode, with the tabs kept together in one tab group
• Follow-up bar: send your next question to every open AI at once
• Ask Puchne: select text on any page, right-click, and send it to your AI tools
• Side panel mode, if you'd rather keep Puchne docked beside the page
• Add your own AI tool with a URL and an input selector
• Recent prompts, stored only on your device
• Light, dark and system themes, and full keyboard access

Privacy
Puchne installs with access to no websites. Chrome asks before Puchne may use a site, only for the AI tools you pick, and you can withdraw access in Settings at any time. Puchne has no server and collects no data: your prompts go straight from your browser to the AI sites you choose.

Good to know
Puchne types into the AI sites the same way you would, so a site redesign can occasionally break one tool until its selector is updated. You can fix a selector yourself in Settings, or report it on GitHub.

Open source (MIT): https://github.com/arshit09/puchne

---

## Category and language

- **Category:** Productivity → Workflow & Planning
- **Language:** English

## Graphic assets

| Field | File |
|-------|------|
| Store icon (128×128) | `icons/app/icon-128.png` (inside the package; artwork in the central 96×96) |
| Screenshot 1 | `store/screenshots/1-grid.png` |
| Screenshot 2 | `store/screenshots/2-overlay.png` |
| Screenshot 3 | `store/screenshots/3-right-click.png` |
| Screenshot 4 | `store/screenshots/4-side-panel.png` |
| Screenshot 5 | `store/screenshots/5-site-access.png` |
| Small promo tile (440×280) | `store/promo/promo-tile-440x280.png` |
| Marquee promo tile (1400×560) | `store/promo/promo-marquee-1400x560.png` |

Upload the screenshots in that order: the store shows the first one largest.

## Additional fields

- **Official URL / Homepage URL:** https://puchne.arshitvaghasiya.com/
- **Support URL:** https://github.com/arshit09/puchne/issues

## Keeping the images current

`tools/screenshots.ps1` recaptures screenshots 2 to 5, the settings screenshots
in `docs/screenshots/`, and the promo images from the current code. Screenshot 1
and `docs/screenshots/grid-view.png` show real answers, so they need signed-in
accounts: redo them by hand from a real send.
