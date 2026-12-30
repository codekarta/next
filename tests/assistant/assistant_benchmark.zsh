#!/bin/zsh -f
# Run after ask on. Capture proposals as data, never as executable shell input.
emulate -L zsh
set -eu
here=${0:A:h}
source "${here:h:h}/shell/assistant.zsh"
_next_ask_enabled && _next_ask_ready || { print -u2 'Run ask on first.'; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir src docs
print -rl -- alpha beta alpha gamma > notes.txt
print -rl -- red green blue > colors.txt
print -rl -- error ok error > app.log
print -r -- 'class Main {}' > src/Main.java
touch .hidden 'two words.txt'
# Intercept before print -z so a test cannot put commands on the user's prompt.
_next_proposal() { print -r -- "$1"; }
print -r -- $'Category\tRequest\tReference\tProposal'
while IFS='|' read -r category question reference; do
  [[ -n $category ]] || continue
  _next_ask_enabled && _next_ask_ready || { print -u2 'Assistant stopped during run.'; exit 1; }
  if ! answer=$(ask "$question" </dev/null 2>/dev/null); then
    answer=${answer:-NO_COMMAND}
  fi
  answer=${answer//$'\n'/\\n}
  answer=${answer//$'\t'/\\t}
  answer=${answer//$work/<fixture>}
  print -r -- "$category"$'\t'"$question"$'\t'"$reference"$'\t'"$answer"
done < "${1:-$here/assistant_cases.txt}"
