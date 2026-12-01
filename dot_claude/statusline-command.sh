#!/bin/bash
input=$(cat)

DIR=$(echo "$input" | jq -r '.workspace.current_dir')
MODEL=$(echo "$input" | jq -r '.model.display_name // empty')
COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
CTX_SIZE=$(echo "$input" | jq -r '.context_window.context_window_size // 0')
CTX_USED=$(echo "$input" | jq -r '(.context_window.current_usage // {}) | (.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0)')
# "// empty" produces no output when rate_limits is absent
FIVE_H=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
WEEK=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

COST_FMT=$(printf '$%.2f' "$COST")

CYAN='\033[36m'; WHITE='\033[97m'; GREEN='\033[32m'; YELLOW='\033[33m'; RED='\033[31m'; BRGREEN='\033[1;92m'; PURPLE='\033[1;38;2;188;153;212m'; DIM='\033[2m'; RESET='\033[0m'

# Helper: build a 10-block bar with color for a given integer percentage
make_bar() {
  local pct=$1
  local color
  if [ "$pct" -ge 90 ]; then color="$RED"
  elif [ "$pct" -ge 70 ]; then color="$YELLOW"
  else color="$GREEN"; fi
  local filled=$((pct / 10)); local empty=$((10 - filled))
  printf -v _fill "%${filled}s"; printf -v _pad "%${empty}s"
  echo -e "${color}${_fill// /█}${_pad// /░}${RESET}"
}

fmt_tokens() {
  local n=$1
  if [ "$n" -ge 1000000 ]; then
    local m
    m=$(awk -v n="$n" 'BEGIN { printf "%.1f", n / 1000000 }')
    echo "${m%.0}M"
  elif [ "$n" -ge 1000 ]; then
    awk -v n="$n" 'BEGIN { printf "%.0fK", n / 1000 }'
  else
    echo "$n"
  fi
}

# Line 1: jj workspace name, or git branch as fallback
REPO_LINE=""
if [ -n "$DIR" ] && [ -d "$DIR" ]; then
  JJ_WS_ROOT=$(cd "$DIR" && jj workspace root --no-pager 2>/dev/null)
  if [ -n "$JJ_WS_ROOT" ]; then
    # The workspace name is the final component of the workspace root path
    JJ_WS_NAME=$(basename "$JJ_WS_ROOT")
    if [ -n "$JJ_WS_NAME" ]; then
      JJ_DESC=$(cd "$DIR" && jj log --no-graph -r @ --template 'description' --no-pager 2>/dev/null | head -1)
      if [ -n "$JJ_DESC" ]; then
        DESC_PART=" ${GREEN}${JJ_DESC}${RESET}"
      else
        DESC_PART=" ${DIM}(no description)${RESET}"
      fi
      JJ_BM=$(cd "$DIR" && jj log -r 'closest_bookmark(@)' --no-graph -T 'bookmarks ++ "\n"' --no-pager 2>/dev/null | awk 'NF { print $1; exit }')
      JJ_WS=$(cd "$DIR" && jj workspace list --no-pager -T 'if(current_workspace, name) ++ "\n"' 2>/dev/null | awk 'NF { name = $0 } END { if (NR > 1) print name }')
      WS_PART=""
      [ -n "$JJ_WS" ] && WS_PART=" ${BRGREEN}${JJ_WS}@${RESET}"
      BM_PART=""
      if [ -n "$JJ_BM" ]; then
        [ "${#JJ_BM}" -gt 20 ] && JJ_BM="${JJ_BM:0:20}…"
        BM_PART=" ${PURPLE}(🌿 ${JJ_BM})${RESET}"
      fi
      REPO_LINE="🛠️ ${WHITE}${JJ_WS_NAME}${RESET}${DESC_PART}${BM_PART}${WS_PART}"
    fi
  else
    # Fall back to git branch if not in a jj workspace
    GIT_BRANCH=$(cd "$DIR" && git branch --show-current 2>/dev/null)
    if [ -n "$GIT_BRANCH" ]; then
      REPO_LINE="🌿 ${WHITE}${GIT_BRANCH}${RESET}"
    fi
  fi
fi

LINE1="${CYAN}${MODEL}${RESET}"
[ -z "$MODEL" ] && LINE1=""
[ -n "$REPO_LINE" ] && LINE1="${LINE1:+$LINE1 | }${REPO_LINE}"
[ -n "$LINE1" ] && echo -e "$LINE1"

# Line 2: Context bar, rate limits, cost
CTX_BAR=$(make_bar "$PCT")
[ "$CTX_USED" -eq 0 ] && CTX_USED=$((CTX_SIZE * PCT / 100))
CTX_PART="🧠 ${CTX_BAR} ${PCT}%"
[ "$CTX_SIZE" -gt 0 ] && CTX_PART="🧠 ${CTX_BAR} $(fmt_tokens "$CTX_USED")/$(fmt_tokens "$CTX_SIZE") (${PCT}%)"

# Rate limit bars (only when data is present)
LIMITS=""
if [ -n "$FIVE_H" ]; then
  FIVE_H_INT=$(printf '%.0f' "$FIVE_H")
  FIVE_BAR=$(make_bar "$FIVE_H_INT")
  LIMITS="5h: ${FIVE_BAR} ${FIVE_H_INT}%"
fi
if [ -n "$WEEK" ]; then
  WEEK_INT=$(printf '%.0f' "$WEEK")
  WEEK_BAR=$(make_bar "$WEEK_INT")
  LIMITS="${LIMITS:+$LIMITS | }7d: ${WEEK_BAR} ${WEEK_INT}%"
fi

[ -n "$LIMITS" ] && echo -e "${CTX_PART} | $LIMITS | ${YELLOW}${COST_FMT}${RESET}" || echo -e "${CTX_PART} | ${YELLOW}${COST_FMT}${RESET}"
