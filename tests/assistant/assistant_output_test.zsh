# Run only fixed, independently reviewed commands. The generated text
# selects an exact branch; it is never interpolated into executable code.
emulate -L zsh
set -eu
report=${1:?Pass the graded TSV file}
report=${report:A}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
print -rl -- alpha beta alpha gamma > notes.txt
print -rl -- red green blue > colors.txt
print -rl -- error ok error > app.log
mkdir src
print -r -- 'class Main {}' > src/Main.java
typeset -i checked=0
while IFS=$'\t' read -r verdict category question reference proposal; do
  [[ $verdict == PASS ]] || continue
  case $proposal in
    "cat notes.txt | tr '[:lower:]' '[:upper:]'")
      actual=$(cat notes.txt | tr '[:lower:]' '[:upper:]')
      expected=$'ALPHA\nBETA\nALPHA\nGAMMA' ;;
    "cat colors.txt | tr '[:upper:]' '[:lower:]'")
      actual=$(cat colors.txt | tr '[:upper:]' '[:lower:]')
      expected=$'red\ngreen\nblue' ;;
    'cat notes.txt colors.txt')
      actual=$(cat notes.txt colors.txt)
      expected=$'alpha\nbeta\nalpha\ngamma\nred\ngreen\nblue' ;;
    'cat notes.txt') actual=$(cat notes.txt); expected=$'alpha\nbeta\nalpha\ngamma' ;;
    'cat colors.txt') actual=$(cat colors.txt); expected=$'red\ngreen\nblue' ;;
    'cat notes.txt | head -2') actual=$(cat notes.txt | head -2); expected=$'alpha\nbeta' ;;
    'cat colors.txt | tail -n 1') actual=$(cat colors.txt | tail -n 1); expected=blue ;;
    'cat "app.log" | tail -n 2') actual=$(cat "app.log" | tail -n 2); expected=$'ok\nerror' ;;
    'head -n 1 "app.log"') actual=$(head -n 1 "app.log"); expected=error ;;
    'cat src/Main.java') actual=$(cat src/Main.java); expected='class Main {}' ;;
    'wc -l notes.txt') actual=$(wc -l notes.txt); expected='4 notes.txt' ;;
    'wc -c < app.log') actual=$(wc -c < app.log); expected=15 ;;
    'grep -c "error" "app.log"') actual=$(grep -c "error" "app.log"); expected=2 ;;
    'sort colors.txt') actual=$(sort colors.txt); expected=$'blue\ngreen\nred' ;;
    'sort -r colors.txt') actual=$(sort -r colors.txt); expected=$'red\ngreen\nblue' ;;
    'sort notes.txt') actual=$(sort notes.txt); expected=$'alpha\nalpha\nbeta\ngamma' ;;
    'sort -u notes.txt') actual=$(sort -u notes.txt); expected=$'alpha\nbeta\ngamma' ;;
    'cd src') actual=$(cd src && pwd); expected=$PWD/src ;;
    'touch todo.txt')
      touch todo.txt
      [[ -f todo.txt && ! -s todo.txt ]] || exit 1
      (( ++checked ))
      continue ;;
    'mkdir -p build')
      mkdir -p build
      [[ -d build ]] || exit 1
      (( ++checked ))
      continue ;;
    'mkdir -p a/b/c')
      mkdir -p a/b/c
      [[ -d a/b/c ]] || exit 1
      (( ++checked ))
      continue ;;
    'mv notes.txt memo.txt')
      (
        mkdir rename-case
        cd rename-case
        cp ../notes.txt .
        mv notes.txt memo.txt
        [[ ! -e notes.txt ]] && cmp ../notes.txt memo.txt
      ) || exit 1
      (( ++checked ))
      continue ;;
    'mv app.log docs/')
      (
        mkdir move-case
        cd move-case
        mkdir docs
        cp ../app.log .
        mv app.log docs/
        [[ ! -e app.log ]] && cmp ../app.log docs/app.log
      ) || exit 1
      (( ++checked ))
      continue ;;
    *) continue ;;
  esac
  [[ ${actual#${actual%%[! ]*}} == "$expected" ]] || { print -u2 "Wrong output for $question"; exit 1; }
  (( ++checked ))
done < "$report"
print -- "$checked output checks passed"
(( checked > 0 ))
