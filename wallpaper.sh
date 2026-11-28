#!/bin/zsh
# Live video wallpaper for Claude Desktop (macOS). Usage: ./wallpaper.sh on [video.mp4] | off | copy [video.mp4]
set -euo pipefail
DIR=${0:A:h}
PORT=${CVW_PORT:-8787}
STATE=${TMPDIR:-/tmp}/claude-video-wallpaper
PIDFILE=$STATE/server.pid
DEVSET="$HOME/Library/Application Support/Claude/developer_settings.json"
mkdir -p "$STATE"

die() { print -u2 "error: $*"; exit 1; }

stop_server() {
  [[ -f $PIDFILE ]] && kill "$(<$PIDFILE)" 2>/dev/null || true
  rm -f "$PIDFILE"
}

start_server() {
  local video=$1
  [[ -f $video ]] || die "video not found: $video"
  stop_server
  python3 -I "$DIR/serve.py" "$video" "$PORT" >"$STATE/server.log" 2>&1 &
  print $! >"$PIDFILE"
  for _ in {1..30}; do
    curl -sf -o /dev/null -r 0-0 "http://127.0.0.1:$PORT/video.mp4" && return 0
    sleep 0.1
  done
  die "video server did not start (see $STATE/server.log)"
}

dev_menu_ready() {
  osascript -e 'tell application "System Events" to tell process "Claude" to exists menu item "Show Dev Tools" of menu 1 of menu bar item "Developer" of menu bar 1' 2>/dev/null | grep true >/dev/null
}

ensure_dev_mode() {
  ps -axo comm | grep "/Claude.app/Contents/MacOS/Claude$" >/dev/null || die "Claude is not running"
  dev_menu_ready && return 0
  if ! grep -q '"allowDevTools": *true' "$DEVSET" 2>/dev/null; then
    die "Developer Mode is off. Enable it in Claude: Help > Troubleshooting > Enable Developer Mode (Claude restarts), then run this again."
  fi
  die "Developer Mode is on but Claude has not restarted since (or this terminal lacks Accessibility permission). Quit and reopen Claude, then run this again."
}

# Paste $1 (a file) into the main window's DevTools console, then close DevTools.
run_in_console() {
  local js=$1 old
  old=$(pbpaste 2>/dev/null || true)
  pbcopy <"$js"
  osascript <<'OSA' || { print -r -- "$old" | pbcopy; die "automation failed: give this terminal Accessibility permission (System Settings > Privacy & Security > Accessibility), or use: ./wallpaper.sh copy"; }
tell application "Claude" to activate
delay 0.5
tell application "System Events" to tell process "Claude"
  click menu item "Show Dev Tools" of menu 1 of menu bar item "Developer" of menu bar 1
  delay 1.5
  if name of front window does not start with "DevTools" then error "DevTools window did not open"
  -- open the Console panel through the command menu, then paste and run
  keystroke "p" using {command down, shift down}
  delay 0.4
  keystroke "Show Console"
  delay 0.6
  key code 36
  delay 0.6
  keystroke "allow pasting"
  key code 36
  delay 0.3
  keystroke "v" using {command down}
  delay 0.3
  key code 36
  delay 1.0
  if name of front window starts with "DevTools" then keystroke "w" using {command down}
end tell
OSA
  print -r -- "$old" | pbcopy
}

build_injector() {
  sed "s#__CVW_SRC__#http://127.0.0.1:$PORT/video.mp4#" "$DIR/inject.js" >"$STATE/inject.js"
}

case ${1:-} in
  on)
    video=${2:-${CVW_VIDEO:-}}
    [[ -n $video ]] || die "usage: $0 on /path/to/video.mp4"
    ensure_dev_mode
    start_server "${video:A}"
    build_injector
    run_in_console "$STATE/inject.js"
    print "wallpaper on (lasts until Claude reloads or restarts). Turn off: $0 off"
    ;;
  off)
    if dev_menu_ready; then
      print 'window.__cvw?.off()' >"$STATE/off.js"
      run_in_console "$STATE/off.js"
    else
      print "Developer menu not available; restart Claude to remove the wallpaper."
    fi
    stop_server
    print "wallpaper off"
    ;;
  copy)
    video=${2:-${CVW_VIDEO:-}}
    [[ -n $video ]] || die "usage: $0 copy /path/to/video.mp4"
    start_server "${video:A}"
    build_injector
    pbcopy <"$STATE/inject.js"
    print "Injector copied. In Claude: Developer > Show Dev Tools > Console, paste, press Return."
    ;;
  *)
    print "usage: $0 on <video.mp4> | off | copy <video.mp4>"; exit 1 ;;
esac
