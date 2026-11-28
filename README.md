# claude-video-wallpaper

Play your own looping video as a live wallpaper behind the Claude Desktop app on macOS.
The app's panels turn translucent so the video shows through and text stays readable.

Nothing in `/Applications/Claude.app` is changed. The wallpaper lives inside the running
page and is gone after Claude reloads or restarts; run `on` again to bring it back.

## Requirements

- macOS, Claude Desktop (tested on 6.28899.2), `python3` (comes with the Xcode Command Line Tools)
- An `.mp4` video (H.264 or HEVC so the Mac decodes it in hardware). 1080p is plenty.
- Claude's Developer Mode, once: **Help > Troubleshooting > Enable Developer Mode**. Claude
  restarts and shows a **Developer** menu. (This writes
  `~/Library/Application Support/Claude/developer_settings.json`; turn it off again from the same menu.)
- The terminal you run the script from needs **Accessibility** permission
  (System Settings > Privacy & Security > Accessibility), because the script clicks
  Developer > Show Dev Tools and pastes into the console for you. Claude's own built-in
  terminal panel already works.

While `on`/`off` run (about 10 seconds) DevTools flashes up and closes; don't type meanwhile.
Every keystroke is checked against the focused window first, so nothing is typed into
Claude's message box if DevTools fails to open; the script stops instead.

## Use

```bash
git clone <this repo> && cd claude-video-wallpaper
./wallpaper.sh on ~/Movies/my-ocean.mp4   # start (Claude must be running)
./wallpaper.sh off                         # stop
```

Re-apply after restarting Claude: run the same `on` line again.

No Accessibility permission? Do it by hand:

```bash
./wallpaper.sh copy ~/Movies/my-ocean.mp4
```

then in Claude: **Developer > Show Dev Tools**, open the **Console** tab, paste, press Return.
The first paste may ask you to type `allow pasting`. To stop: paste `__cvw.off()`, or restart Claude.

## How it works

- `serve.py` serves only your video, only on `127.0.0.1` (port 8787, change with `CVW_PORT`).
- `inject.js` adds a muted, looping `<video>` and pauses it while the window is hidden.
  - If a Claude theme with a backdrop is active, the video goes into the app's own backdrop
    slot (`[data-engine-backdrop]`), replacing the theme's picture. The app keeps text readable
    there itself. The backdrop covers the chat area; the sidebar stays solid.
  - Without such a theme (recommended), the video covers the whole window, sidebar included.
    Large solid panels turn transparent and one scrim in Claude's own surface colour keeps text
    readable; it follows light/dark by itself. Dialogs, menus and small cards stay solid.
- claude.ai's security policy blocks loading media straight from `127.0.0.1`, so the page
  fetches the file once and plays it from a `blob:` URL.
- The conversation fades out just before it slides under the message box and the title bar,
  so text never shows through them (follows the box as it grows, per chat panel).
- Tune it with `SCRIM` at the top of `inject.js` (lower = more video).
- To use a backdrop theme's slot instead, keep the theme on; to get the full window, turn the theme
  off (in `~/.claude/settings.json` set its `enabledPlugins` entry to `false`). A theme that was
  already applied stays until it is cleared or Claude restarts.

## Limits

- Verified on Claude 6.28899.2 in dark mode, both with a backdrop theme and full window.
  Not verified: light mode.
- Developer Mode stays on until you turn it off (Help > Troubleshooting).
- Lasts until Claude reloads or restarts.
- Built against Claude's current page structure; an app update can break or change the look.
- With a backdrop theme on, the video only fills the area that theme's backdrop covers.
