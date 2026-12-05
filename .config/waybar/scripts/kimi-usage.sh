#!/usr/bin/env bash
# Waybar module: Kimi subscription quota, e.g. "󰽥 16% 9%" = 5h 16%, 1m 9%.
# Reads the existing Kimi Code credential and caches the last successful response.
# The access token lives 15 min and only Kimi Code refreshes it; this script
# never does (a rotated refresh token could log Kimi Code out), so the module
# goes stale once Kimi Code has been idle for 15 min.
set -uo pipefail

KIMI_HOME="${KIMI_CODE_HOME:-$HOME/.kimi-code}"
CREDENTIALS="$KIMI_HOME/credentials/kimi-code.json"
BASE_URL="${KIMI_CODE_BASE_URL:-https://api.kimi.com/coding/v1}"
DIR="/run/user/$UID/kimi-usage"
CACHE="$DIR/usage.json"
ICON=$'\U000F0F65' # nf-md-moon_waning_crescent

umask 077
mkdir -p "$DIR"

now=$(date +%s)
{ read -r token; read -r exp; } < <(jq -r '.access_token // "", (.expires_at // 0 | floor)' \
    "$CREDENTIALS" 2>/dev/null)

err=""
if [[ -z "${token:-}" ]]; then
    err="没有 token，运行 kimi 登录后恢复"
elif (( ${exp:-0} <= now )); then
    err="token 已过期，运行 kimi 后恢复" # skip the fetch: it can only 401
else
    code=$(printf 'header = "Authorization: Bearer %s"\n' "$token" |
        curl -sS --max-time 8 -o "$CACHE.$$" -w '%{http_code}' --config - "${BASE_URL%/}/usages" 2>/dev/null)
    if [[ $code == 200 ]] && jq -e '.usages | type == "object"' "$CACHE.$$" >/dev/null 2>&1; then
        mv -f "$CACHE.$$" "$CACHE"
    else
        case ${code:-000} in
            000) err="连不上 api.kimi.com" ;;
            401) err="token 失效，运行 kimi 后恢复" ;;
            429) err="被限流" ;;
            *) err="HTTP $code" ;;
        esac
    fi
    rm -f "$CACHE.$$"
fi

newest=0
[[ -f "$CACHE" ]] && newest=$(stat -c %Y "$CACHE" 2>/dev/null)

jq -c --argjson newest "${newest:-0}" --arg err "$err" --arg icon "$ICON" '
    def epoch: if type == "number" then .
        else try (sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601) catch null end;
    def win($k): .usages[$k] as $w
        | ($w.used_ratio | if type == "number" then . else try tonumber catch null end) as $r
        | if ($w | type) != "object" or $r == null then null else
            {p: (if $r <= 0 then 0 elif $r >= 1 then 100 else ($r * 100 | round) end),
             t: ($w.reset_time | epoch)}
            | if .t != null and .t <= now then .p = 0 else . end
          end;
    def left: (. - now | floor) as $s
        | if $s >= 86400 then "\($s / 86400 | floor)d\($s % 86400 / 3600 | floor)h"
          elif $s >= 3600 then "\($s / 3600 | floor)h\($s % 3600 / 60 | floor)m"
          else "\($s / 60 | floor)m" end;
    def row($label; $fmt): "\($label) \(("   " + (.p | tostring))[-3:])%"
        + if .t == null then ""
          elif .t <= now then " · 已重置"
          else " · 重置 \(.t | strflocaltime($fmt))（\(.t | left)）" end;
    (. | win("limit_5h")) as $f
    | (. | win("limit_month_total")) as $w
    | ($err != "") as $stale
    | if $f == null and $w == null then
        {text: "\($icon) --", class: "stale",
         tooltip: "Kimi 用量：\(if $stale then $err else "暂无数据" end)"}
      else
        ([$f.p, $w.p] | map(. // 0) | max) as $max
        | {
            text: "\($icon) \($f.p | if . == null then "-" else "\(.)%" end) \($w.p | if . == null then "-" else "\(.)%" end)",
            class: (if $stale then "stale"
                    elif $max >= 90 then "critical"
                    elif $max >= 70 then "warning"
                    else "normal" end),
            tooltip: ([
                (if $stale then "数据过期：\($err)（数据截至 \($newest | strflocaltime("%m-%d %H:%M"))）" else empty end),
                (if $f then $f | row("5h"; "%H:%M") else "5h   -" end),
                (if $w then $w | row("1m"; "%m-%d %H:%M") else "1m   -" end)
            ] | join("\n"))
          }
      end' "$CACHE" 2>/dev/null ||
    jq -nc --arg err "$err" --arg icon "$ICON" '{text: "\($icon) --", class: "stale",
        tooltip: "Kimi 用量：\(if $err != "" then $err else "暂无数据" end)"}'
