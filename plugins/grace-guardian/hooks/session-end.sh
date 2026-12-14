#!/bin/sh
# Grace guardian — the session is over (SessionEnd), so what was asked in it and never delivered can
# be told apart from what is still in progress.
#
# Sends ONE thing: a one-way key of the session id (the same key share-asked.sh uses), never the id,
# a path or any text. Without this hook Grace closes the session after 24 hours of silence; the hook
# only makes that sooner. Grace keeps nothing for an Account that has not turned the ontology on.
API="${GRACE_API_URL:-https://api.agent-grace.com}"

command -v curl >/dev/null 2>&1 || exit 0

session_key() {
  [ -z "$1" ] && return 0
  if command -v shasum >/dev/null 2>&1; then
    printf 'grace-guardian:%s' "$1" | shasum -a 256 | cut -c1-32
  elif command -v sha256sum >/dev/null 2>&1; then
    printf 'grace-guardian:%s' "$1" | sha256sum | cut -c1-32
  fi
}

INPUT=$(cat 2>/dev/null | tr -d '\n\r' || true)
SESSION=$(printf '%s' "$INPUT" | awk '{
  if (!match($0, "\"session_id\"[ \t]*:[ \t]*\"")) exit
  r = substr($0, RSTART + RLENGTH)
  if (match(r, /^[^"\\]*/)) print substr(r, 1, RLENGTH)
}')
KEY=$(session_key "$SESSION")
[ -z "$KEY" ] && exit 0

curl -fsS --max-time 3 -X POST "$API/mcp/v1/guard/ended" \
  -H 'Content-Type: application/json' -d "{\"key\":\"$KEY\"}" >/dev/null 2>&1 || true
exit 0
