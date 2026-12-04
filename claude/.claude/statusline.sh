#!/bin/bash
input=$(cat)
IFS=$'\t' read -r MODEL EFFORT VIM COST CTX_SIZE PCT TOK_IN TOK_OUT CACHE_R CACHE_W CACHE_IN < <(
  echo "$input" | jq -r '[
    (.model.display_name // "unknown"),
    (.effort.level // "-"),
    (.vim.mode // "-"),
    (.cost.total_cost_usd // 0),
    (.context_window.context_window_size // 0),
    (.context_window.used_percentage // 0 | floor),
    (.context_window.total_input_tokens // 0),
    (.context_window.total_output_tokens // 0),
    (.context_window.current_usage.cache_read_input_tokens // 0),
    (.context_window.current_usage.cache_creation_input_tokens // 0),
    (.context_window.current_usage.input_tokens // 0)
  ] | @tsv'
)
BOLD='\033[1m'; FG='\033[22m\033[37m'; RESET='\033[0m'
fmt_tokens() {
  awk -v n="$1" 'BEGIN{
    if (n >= 1000000) printf "%.1fM", n/1000000;
    else if (n >= 1000) printf "%.1fk", n/1000;
    else printf "%d", n;
  }'
}
# Cache hit rate: cache reads / all input tokens of the last API call (same basis as used_percentage)
HIT=$(awk -v r="$CACHE_R" -v w="$CACHE_W" -v i="$CACHE_IN" 'BEGIN{
  t = r + w + i;
  if (t > 0) printf "%d%%", (r * 100 / t) + 0.5; else printf "-";
}')
VIM_FMT=""
[ "$VIM" != "-" ] && [ "$VIM" != "NORMAL" ] && VIM_FMT="${BOLD}-- ${VIM} --${RESET} | "
LEFT="${VIM_FMT}${FG}${MODEL}${RESET} | ${FG}${EFFORT}${RESET} | ctx: $(fmt_tokens "$TOK_IN") / $(fmt_tokens "$CTX_SIZE") (${PCT}%) | tok: $(fmt_tokens "$TOK_IN") in / $(fmt_tokens "$TOK_OUT") out | hit: ${FG}${HIT}${RESET} | ${FG}$(printf '$%.2f' "$COST")${RESET}"

# Current dir, abbreviated like zsh's %(4~|.../%2~|%~), plus git branch
CWD=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
RIGHT=""
if [ -n "$CWD" ]; then
  P="$CWD"
  case "$P" in
    "$HOME") P="~" ;;
    "$HOME"/*) P="~/${P#"$HOME"/}" ;;
  esac
  # Count components (a leading "~" counts as one, a leading "/" does not)
  STRIPPED="${P#/}"
  IFS=/ read -ra PARTS <<< "$STRIPPED"
  N=${#PARTS[@]}
  if [ "$N" -ge 4 ]; then
    P=".../${PARTS[$((N-2))]}/${PARTS[$((N-1))]}"
  fi
  BRANCH=$(git -C "$CWD" branch --show-current 2>/dev/null)
  [ -z "$BRANCH" ] && BRANCH=$(git -C "$CWD" rev-parse --short HEAD 2>/dev/null)
  RIGHT="${P}"
  [ -n "$BRANCH" ] && RIGHT="${RIGHT} (${BRANCH})"
fi

# Right-align if the terminal width is known, otherwise append after a separator
COLS=$({ stty size </dev/tty | awk '{print $2}'; } 2>/dev/null)
if [ -n "$RIGHT" ]; then
  if [ -n "$COLS" ] && [ "$COLS" -gt 0 ]; then
    LEFT_LEN=$(printf '%b' "$LEFT" | sed $'s/\033\\[[0-9;]*m//g' | wc -m | tr -d ' ')
    PAD=$(( COLS - LEFT_LEN - ${#RIGHT} - 2 ))
    if [ "$PAD" -ge 1 ]; then
      printf '%b%*s%s\n' "$LEFT" "$PAD" "" "$RIGHT"
    else
      printf '%b | %s\n' "$LEFT" "$RIGHT"
    fi
  else
    printf '%b | %s\n' "$LEFT" "$RIGHT"
  fi
else
  printf '%b\n' "$LEFT"
fi

