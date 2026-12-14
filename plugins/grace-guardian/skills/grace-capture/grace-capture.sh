#!/bin/sh
# grace-capture — sends one piece of proof for a Grace review criterion to the review's upload
# address, and prints the capture's id. A screenshot of a page (`--url`), a command's output
# (`--run`) or a file (`--file`). POSIX sh, no dependency but curl and, for a screenshot, Chrome or
# Chromium headless (Playwright through npx otherwise).
#
# Nothing here runs on its own: the agent calls it, through its own shell tool and permissions.
set -u

usage() {
  cat <<'USAGE'
usage: grace-capture.sh --to <upload address> (--url <page> [--phone|--size WxH] | --run "<command>" | --file <path> [--command "<command>"])
USAGE
  exit 2
}

TO="" URL="" RUN="" FILE="" COMMAND="" SIZE="1280,800" SCALE=1
while [ $# -gt 0 ]; do
  case "$1" in
    --to) TO="${2:-}"; shift ;;
    --url) URL="${2:-}"; shift ;;
    --run) RUN="${2:-}"; shift ;;
    --file) FILE="${2:-}"; shift ;;
    --command) COMMAND="${2:-}"; shift ;;
    --phone) SIZE="375,812"; SCALE=2 ;;
    --size) SIZE=$(printf '%s' "${2:-}" | tr 'x' ','); shift ;;
    -h|--help) usage ;;
    *) echo "grace-capture: unknown option $1" >&2; usage ;;
  esac
  shift
done

# The address is the one from the review brief, and nothing else: a capture never goes anywhere else.
case "$TO" in
  https://*/guard/captures/*|http://localhost:*/guard/captures/*|http://127.0.0.1:*/guard/captures/*) ;;
  *) echo "grace-capture: --to must be the upload address from the review brief (…/guard/captures/<token>)." >&2; exit 2 ;;
esac
command -v curl >/dev/null 2>&1 || { echo "grace-capture: curl is needed." >&2; exit 1; }

TMP=$(mktemp -d 2>/dev/null || mktemp -d -t grace-capture)
trap 'rm -rf "$TMP"' EXIT INT TERM

find_chrome() {
  [ -n "${GRACE_CHROME:-}" ] && [ -x "$GRACE_CHROME" ] && { echo "$GRACE_CHROME"; return; }
  for p in \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
    "/Applications/Chromium.app/Contents/MacOS/Chromium" \
    "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge" \
    "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"; do
    [ -x "$p" ] && { echo "$p"; return; }
  done
  for c in google-chrome google-chrome-stable chromium chromium-browser microsoft-edge; do
    command -v "$c" >/dev/null 2>&1 && { command -v "$c"; return; }
  done
}

send() { # $1 = file, $2 = command (may be empty)
  if [ -n "$2" ]; then
    out=$(curl -sS --fail-with-body -F "file=@$1" -F "command=$2" "$TO")
  else
    out=$(curl -sS --fail-with-body -F "file=@$1" "$TO")
  fi
  code=$?
  echo "$out"
  [ $code -eq 0 ] || { echo "grace-capture: Grace refused it (see above)." >&2; exit 1; }
  id=$(printf '%s' "$out" | sed -n 's/.*"capture":"\([a-z0-9]*\)".*/\1/p')
  [ -n "$id" ] && echo "capture: $id  ← put this in the criterion's \`capture\`"
}

if [ -n "$URL" ]; then
  case "$URL" in http://*|https://*) ;; *) echo "grace-capture: --url must start with http:// or https://" >&2; exit 2 ;; esac
  SHOT="$TMP/screenshot.png"
  CHROME=$(find_chrome)
  if [ -n "$CHROME" ]; then
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --no-first-run --no-default-browser-check \
      --user-data-dir="$TMP/profile" --window-size="$SIZE" --force-device-scale-factor="$SCALE" \
      --virtual-time-budget=5000 --screenshot="$SHOT" "$URL" >/dev/null 2>&1
  fi
  if [ ! -s "$SHOT" ]; then
    command -v npx >/dev/null 2>&1 || { echo "grace-capture: no Chrome or Chromium found, and no npx for Playwright. Install one, or say in the criterion that no screenshot could be taken." >&2; exit 1; }
    echo "grace-capture: no Chrome found, using Playwright (the first time downloads a browser, about 150 MB)." >&2
    PW="playwright@1.52.0"
    npx --yes "$PW" screenshot --viewport-size="$SIZE" --wait-for-timeout=1500 "$URL" "$SHOT" >/dev/null 2>&1 \
      || { npx --yes "$PW" install chromium >/dev/null 2>&1 && npx --yes "$PW" screenshot --viewport-size="$SIZE" --wait-for-timeout=1500 "$URL" "$SHOT" >/dev/null 2>&1; }
  fi
  [ -s "$SHOT" ] || { echo "grace-capture: the screenshot could not be taken. Is the app running at $URL?" >&2; exit 1; }
  send "$SHOT" ""
elif [ -n "$RUN" ]; then
  OUT="$TMP/output.txt"
  sh -c "$RUN" >"$OUT" 2>&1
  status=$?
  printf '\n[exit code %s]\n' "$status" >>"$OUT"
  # Past 95 KB, the end is what shows the result: keep it.
  if [ "$(wc -c <"$OUT" | tr -d ' ')" -gt 95000 ]; then
    tail -c 95000 "$OUT" >"$OUT.cut" && mv "$OUT.cut" "$OUT"
  fi
  send "$OUT" "$RUN"
elif [ -n "$FILE" ]; then
  [ -f "$FILE" ] || { echo "grace-capture: no file at $FILE" >&2; exit 1; }
  send "$FILE" "$COMMAND"
else
  usage
fi
