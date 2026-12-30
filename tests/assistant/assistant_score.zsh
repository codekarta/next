#!/bin/zsh -f
# Grade saved answers offline. Never run a proposal or pass it to eval.
emulate -L zsh
set -eu
here=${0:A:h}
report=${1:?Usage: zsh -f tests/assistant/assistant_score.zsh results.tsv}
typeset -A accepted totals passed outcomes
# Additional reviewed equivalents, keyed by the literal request and command.
while IFS=$'\t' read -r question answer; do
  [[ -n $question ]] && accepted[$question:$answer]=1
done < "$here/assistant_equivalents.tsv"
typeset -i seen=0 correct=0
print -r -- $'Verdict\tCategory\tRequest\tReference\tProposal'
while IFS=$'\t' read -r category question reference answer; do
  [[ $category != Category ]] || continue
  (( ++seen ))
  totals[$category]=$(( ${totals[$category]:-0} + 1 ))
  if [[ $answer == "$reference" || -n ${accepted[$question:$answer]:-} ]]; then
    verdict=PASS
    (( ++correct ))
    passed[$category]=$(( ${passed[$category]:-0} + 1 ))
  elif [[ $answer == NO_COMMAND ]]; then
    verdict=NO_COMMAND
  elif [[ $answer == *'\n'* || $answer == *'\t'* || $answer == *[[:cntrl:]]* ||
          $answer == bash || $answer == sh || $answer == zsh || $answer == *'<tool_call>'* ]]; then
    verdict=INVALID
  else
    verdict=MISMATCH
  fi
  outcomes[$verdict]=$(( ${outcomes[$verdict]:-0} + 1 ))
  print -r -- "$verdict"$'\t'"$category"$'\t'"$question"$'\t'"$reference"$'\t'"${answer//[[:cntrl:]]/?}"
done < "$report"
for category in ${(ok)totals}; do
  print -u2 -- "$category ${passed[$category]:-0}/$totals[$category]"
done
print -u2 -- "Total $correct/$seen"
for verdict in ${(ok)outcomes}; do
  print -u2 -- "$verdict $outcomes[$verdict]"
done
(( seen > 0 && correct == seen ))
