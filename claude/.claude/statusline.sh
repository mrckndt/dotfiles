#!/bin/bash
input=$(cat)
IFS=$'\t' read -r MODEL EFFORT VIM COST TOK_IN < <(
  echo "$input" | jq -r '[
    (.model.display_name // "unknown"),
    (.effort.level // "-"),
    (.vim.mode // "-"),
    (.cost.total_cost_usd // 0),
    (.context_window.total_input_tokens // 0)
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
VIM_FMT=""
[ "$VIM" != "-" ] && [ "$VIM" != "NORMAL" ] && VIM_FMT="${BOLD}-- ${VIM} --${RESET} | "
LEFT="${VIM_FMT}${FG}${MODEL}${RESET} | ${FG}${EFFORT}${RESET} | ctx: $(fmt_tokens "$TOK_IN") | ${FG}$(printf '$%.2f' "$COST")${RESET}"

# Project root (where the session started, stable across cd), abbreviated like
# zsh's %(4~|.../%2~|%~). Branch comes from the current dir; worktree name from
# worktree.name (Claude worktree session) or workspace.git_worktree (any linked worktree).
IFS=$'\x1f' read -r ROOT CWD WT_NAME WT_BRANCH < <(
  echo "$input" | jq -r '[
    (.worktree.original_cwd // .workspace.project_dir // .cwd // .workspace.current_dir // ""),
    (.workspace.current_dir // .cwd // ""),
    (.worktree.name // .workspace.git_worktree // ""),
    (.worktree.branch // "")
  ] | join("\u001f")'
)
RIGHT=""
if [ -n "$ROOT" ]; then
  P="$ROOT"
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
  GIT_DIR_AT="${CWD:-$ROOT}"
  BRANCH="$WT_BRANCH"
  [ -z "$BRANCH" ] && BRANCH=$(git -C "$GIT_DIR_AT" branch --show-current 2>/dev/null)
  [ -z "$BRANCH" ] && BRANCH=$(git -C "$GIT_DIR_AT" rev-parse --short HEAD 2>/dev/null)
  RIGHT="${P}"
  [ -n "$WT_NAME" ] && RIGHT="${RIGHT} [wt:${WT_NAME}]"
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

