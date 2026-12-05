#!/usr/bin/env bash
# Waybar module: Codex (ChatGPT plan) quota, e.g. " 3% 43%" = 5h 3%, 7d 43%.
# Calls the ChatGPT usage endpoint that Codex's /status reads, with the token
# in ~/.codex/auth.json, and caches the last good reply. On any failure the
# cached values show dimmed ("stale").
# Only Codex refreshes the token; this script never does (a rotated refresh
# token could log Codex out), so once the token expires the module stays stale
# until Codex runs again.
set -uo pipefail

export https_proxy=http://127.0.0.1:7890 # chatgpt.com needs the proxy
AUTH="${CODEX_HOME:-$HOME/.codex}/auth.json"
URL="https://chatgpt.com/backend-api/wham/usage"
DIR="/run/user/$UID/codex-usage"
CACHE="$DIR/usage.json"
ICON=$'\uEC81' # nf-cod-openai

umask 077
mkdir -p "$DIR"

now=$(date +%s)
{ read -r token; read -r account; read -r exp; } < <(jq -r '
    .tokens.access_token // "", .tokens.account_id // "",
    (try (.tokens.access_token | split(".")[1] | gsub("-"; "+") | gsub("_"; "/")
          | @base64d | fromjson | .exp) catch 0)' "$AUTH" 2>/dev/null)

err=""
if [[ -z "${token:-}" ]]; then
    err="没有 token，运行 codex login 后恢复"
elif (( ${exp:-0} <= now )); then
    err="token 已过期，运行 codex 后恢复" # skip the fetch: it can only 401
else
    code=$(printf 'header = "Authorization: Bearer %s"\nheader = "ChatGPT-Account-Id: %s"\n' "$token" "$account" |
        curl -sS --max-time 8 -A codex_cli_rs -o "$CACHE.$$" -w '%{http_code}' --config - "$URL" 2>/dev/null)
    # Keep only the fields shown below; the reply also holds the account email.
    if [[ $code == 200 ]] && jq -e '.rate_limit | type == "object"' "$CACHE.$$" >/dev/null 2>&1 &&
        jq -c '{plan_type, rate_limit}' "$CACHE.$$" >"$CACHE.$$.new"; then
        mv -f "$CACHE.$$.new" "$CACHE"
    else
        case ${code:-000} in
            000) err="连不上 chatgpt.com" ;;
            401) err="token 失效，运行 codex 后恢复" ;;
            429) err="被限流" ;;
            *) err="HTTP $code" ;;
        esac
    fi
    rm -f "$CACHE.$$" "$CACHE.$$.new"
fi

ts=0
[[ -f "$CACHE" ]] && ts=$(stat -c %Y "$CACHE" 2>/dev/null)

jq -c --arg err "$err" --argjson ts "${ts:-0}" --arg icon "$ICON" '
    def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
    def win: if (type != "object") or (.used_percent == null) then null else
            {p: (.used_percent | floor), t: .reset_at, s: .limit_window_seconds}
            | if .t != null and .t <= now then .p = 0 else . end
        end;
    def span: if . == null then "?"
        elif . % 86400 == 0 then "\(. / 86400)d"
        else "\(. / 3600 | round)h" end;
    def left: (. - now | floor) as $s
        | if $s >= 86400 then "\($s / 86400 | floor)d\($s % 86400 / 3600 | floor)h"
          elif $s >= 3600 then "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m"
          else "\($s / 60 | floor)m" end;
    def row($fmt): "\(.s | span) \(("   " + (.p | tostring))[-3:])%"
        + if .t == null then ""
          elif .t <= now then " · 已重置"
          else " · 重置 \(.t | strflocaltime($fmt))（\(.t | left)）" end;
    (.rate_limit.primary_window | win) as $f
    | (.rate_limit.secondary_window | win) as $w
    | if $f == null and $w == null then
        {text: "\($icon) --", class: "stale",
         tooltip: ("Codex 用量：\(if $err != "" then $err else "暂无数据" end)" | esc)}
      else
        ([$f.p, $w.p] | map(. // 0) | max) as $max
        | {
            text: "\($icon) \($f.p | if . == null then "-" else "\(.)%" end) \($w.p | if . == null then "-" else "\(.)%" end)",
            class: (if $err != "" then "stale"
                    elif $max >= 90 then "critical"
                    elif $max >= 70 then "warning"
                    else "normal" end),
            tooltip: ([
                (if $err != "" then "数据过期：\($err)" else empty end),
                (if $f then $f | row("%H:%M") else empty end),
                (if $w then $w | row("%m-%d %H:%M") else empty end),
                "\(.plan_type // "?") · 更新 \(if $ts > 0 then $ts | strflocaltime("%H:%M") else "?" end)"
            ] | join("\n") | esc)
          }
      end' "$CACHE" 2>/dev/null ||
    jq -nc --arg err "$err" --arg icon "$ICON" '{text: "\($icon) --", class: "stale",
        tooltip: ("Codex 用量：\(if $err != "" then $err else "暂无数据" end)")}'
