# claude-video-wallpaper

Play your own looping video as a live wallpaper behind the Claude Desktop app on macOS.
The app's panels turn translucent so the video shows through and text stays readable.

Unofficial community project, not affiliated with or endorsed by Anthropic.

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
git clone https://github.com/handfooll/claude-video-wallpaper.git && cd claude-video-wallpaper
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

## Known issues

- **Black bar beside the notch.** On MacBooks with a notch, macOS full screen keeps every app
  below the notch and paints the strip around it black; the video can't reach it. In a normal
  window the menu bar strip can also show black. No setting or free tool was found that lets an
  app draw there. Ideas welcome.
- **Parts of the app are not transparent yet:**
  - the native window title bar (traffic lights) in windowed mode, which belongs to the app shell
    outside the page;
  - small surfaces such as code blocks, tool-call rows and the message box (kept solid on purpose
    for readability, but some may look heavy);
  - side panes (Terminal, Browser, Files, Changes), the Settings page and other screens have not
    been checked;
  - dialogs, menus and popovers stay solid on purpose.
- **Light mode** has not been verified.
- **Fragile across app updates.** It relies on Claude's current page structure and class names
  (`[data-engine-backdrop]`, `.epitaxy-chat-panel`, `.epitaxy-approval-card`, the message dock).
  Tested on Claude 6.28899.2, macOS 26.2, one display.
- **Lasts until Claude reloads or restarts**; run `on` again.
- **DevTools flashes up** for a few seconds during `on`/`off`, and it needs Developer Mode, which
  stays on until you turn it off (Help > Troubleshooting).
- With a backdrop theme on, the video only fills the area that theme's backdrop covers.

## Contributing

Issues and pull requests are welcome, especially for the known issues above. Useful things to
include: your Claude version, macOS version, full screen or windowed, light or dark mode, and a
screenshot. To work on the page script, run `./wallpaper.sh copy <video>`, paste it in
Developer > Show Dev Tools > Console, and inspect with the Elements tab. `python3 -I test_server.py`
checks the video server.

## License

MIT, see [LICENSE](LICENSE).
