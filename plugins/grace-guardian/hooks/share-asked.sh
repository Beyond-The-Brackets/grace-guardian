#!/bin/sh
# Grace guardian — the person's request and the agent's plan, for « asked vs delivered ».
#
# Runs on UserPromptSubmit (the prompt) and before ExitPlanMode (the plan). It sends NOTHING unless
# Grace first answers that this session's app chose to share prompts and plans (« full ») — the
# question carries only a one-way key of the session id, never a path or any text. In metadata
# mode, no text leaves the machine: that promise holds because of this question, asked every time.
#
# Why a script and not the `mcp_tool` hooks of share-full.hooks.json: those had to be merged into
# the project's settings by hand, so a « full » choice made in the web app reached no request at
# all. This one ships with the plugin and follows the choice wherever it was made.
#
# Silent by design: on UserPromptSubmit, what a hook prints is added to the agent's context.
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
# The JSON-escaped value of the key `$1`, as it stands: it goes back inside a JSON string as is.
# Matches the KEY followed by a colon, so « "permission_mode":"plan" » is not taken for the plan.
json_value() {
  printf '%s' "$INPUT" | awk -v key="$1" '{
    if (!match($0, "\"" key "\"[ \t]*:[ \t]*\"")) exit
    r = substr($0, RSTART + RLENGTH)
    if (match(r, /^([^"\\]|\\.)*/)) print substr(r, 1, RLENGTH)
  }'
}

KEY=$(session_key "$(json_value session_id)")
[ -z "$KEY" ] && exit 0
case "$(json_value hook_event_name)" in
  UserPromptSubmit) FIELD=prompt ;;
  PreToolUse) FIELD=plan ;;
  *) exit 0 ;;
esac
# Cut long text (a pasted log) before it leaves, then drop an escape the cut left half-written.
VALUE=$(json_value "$FIELD" | cut -c1-8000 | sed -e 's/\\u[0-9a-fA-F]\{0,3\}$//' -e 's/\([^\\]\)\(\\\\\)*\\$/\1\2/')
[ -z "$VALUE" ] && exit 0

# The question first. On a session's first prompt, the authenticated prompt hook that marks the
# session runs at the same time: ask again for up to two seconds before giving up.
shared() {
  curl -fsS --max-time 2 "$API/mcp/v1/guard/shared/$KEY" 2>/dev/null | grep -q '"full":true'
}
TRIES=0
until shared; do
  TRIES=$((TRIES + 1))
  [ "$TRIES" -ge 3 ] && exit 0
  sleep 1
done

BODY="{\"key\":\"$KEY\",\"$FIELD\":\"$VALUE\"}"
if [ -n "${GRACE_SHARE_ASKED_DRY_RUN:-}" ]; then
  # For the plugin's tests: the body that would leave, once Grace said yes.
  printf '%s\n' "$BODY" >&2
  exit 0
fi
curl -fsS --max-time 2 -X POST "$API/mcp/v1/guard/asked" \
  -H 'Content-Type: application/json' -d "$BODY" >/dev/null 2>&1 || true
exit 0
