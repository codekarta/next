#!/bin/zsh
# Checks background loading of personal startup files in a real pseudo-terminal.
set -eu
root=${0:A:h:h}
tmp=$(mktemp -d)
tmp=${tmp:A}
trap 'zpty -d sh 2>/dev/null; rm -rf "$tmp"' EXIT
trap 'print -u2 "background_test.zsh:$LINENO failed"' ZERR
unset ZDOTDIR TERMINAL_ZDOTDIR TERMINAL_NORC TERMINAL_NATIVE TERMINAL_OPEN_FILES NEXT_LOAD_SHELL_RC NEXT_LOAD_BASH_RC NEXT_LOAD_BACKGROUND XDG_CACHE_HOME
zmodload zsh/zpty zsh/zselect zsh/datetime zsh/stat

fresh() { home=$tmp/$1; mkdir -p "$home"; }
screen=''
drain() {
  local chunk
  while zpty -r sh chunk 2>/dev/null; do screen+=$chunk; done
  return 0
}
await() {
  local -F end=$(( EPOCHREALTIME + 10 ))
  while (( EPOCHREALTIME < end )); do
    drain
    if eval "$1"; then return 0; fi
    zselect -t 2 || true
  done
  print -u2 -- "timed out waiting for $1: ${(V)screen}"
  return 1
}
open_shell() {
  screen=''
  rm -f $home/out
  zpty -b sh "cd ${(q)home}; stty rows 30 cols 120; TERM=xterm-256color HOME=${(q)home} ZDOTDIR=${(q)root}/shell /bin/zsh -i"
  await '[[ $screen == *$'"'"'\e[?2004h'"'"'* ]]'
}
# Runs $1 in the shell and leaves what it wrote to $home/out in REPLY.
ask() {
  rm -f $home/out
  zpty -w -n sh "{ $1 ; } > $home/out.tmp 2>&1; mv $home/out.tmp $home/out"$'\r'
  await '[[ -e $home/out ]]'
  REPLY=$(< $home/out)
}
check() {
  ask "$1"
  if [[ $REPLY != "$2" ]]; then
    print -u2 -- "$1 => [$REPLY], wanted [$2]"
    return 1
  fi
}
close_shell() { zpty -d sh; }
wait_settled() {
  local i
  for i in {1..100}; do
    ask 'print $_tbg_fd'
    [[ $REPLY == -1 ]] && return 0
    zselect -t 5 || true
  done
  return 1
}

fresh main
print 'export FROM_INC=one; GONE=1; alias gone="print gone"' > $home/inc
cat > $home/.zshrc <<'EOF'
# Hold loading until the test releases it.
while [[ ! -e $HOME/go ]]; do sleep 0.05; done
print noise-from-rc
typeset GLOBAL_VAR=kept
export EXPORTED='two words'
ARR=(a '' 'c d')
typeset -A MAP=(k v)
typeset -i NUM=7
export PATH="/opt/first:$PATH:/opt/last"
alias hello='print hi'
alias grep='grep --color=auto'
alias ls='ls -G'
fn() { print "fn-$GLOBAL_VAR" }
files() { print user-files }
PROMPT='mine> '
source $HOME/inc
autoload -Uz compinit; compinit -i -d $HOME/dump; compdef _files mycmd
EOF
cat > $home/.nextrc <<'EOF'
alias mine='print mine'
export OVERRIDE=next
EOF

# First launch: the prompt is up before loading ends, and a command waits for it.
open_shell
zpty -w -n sh 'hello > $HOME/first'$'\r'
zselect -t 60 || true
drain
[[ ! -e $home/first ]]
[[ $screen == *'Loading startup files'* ]]
touch $home/go
await '[[ -s $home/first ]]'
[[ $(< $home/first) == hi ]]
check 'fn; print -r -- $EXPORTED $#ARR $MAP[k] $NUM' $'fn-kept\ntwo words 3 v 7'
check 'print ${path[1]:t} $path[2] $path[-1]' 'bin /opt/first /opt/last'
check 'print $aliases[grep] ${+aliases[ls]} $_comps[mycmd] $OVERRIDE' 'bgrep 0 _files next'
check '[[ $functions[files] == *FILES_CD_FILE* && $PROMPT != mine* ]] && print ok' ok
check 'print ${widgets[_accept_path]}' user:_accept_path
check 'printenv EXPORTED' 'two words'
drain
[[ $screen != *noise-from-rc* ]]
close_shell

cache=( $home/.cache/next-shell/startup-*.zsh )
(( $#cache == 1 ))
typeset -A st
zstat -H st $cache[1]; (( (st[mode] & 8#077) == 0 ))
zstat -H st $home/.cache/next-shell; (( (st[mode] & 8#077) == 0 ))

# Later launches reuse the saved result at once and pick up changes afterwards.
rm $home/go
print 'export FROM_INC=two; alias added="print added"' > $home/inc
check_cmd='hello; print $FROM_INC $_tbg_cold ${path[1]:t} $path[2] $_comps[mycmd]'
open_shell
check "$check_cmd" $'hi\none 0 bin /opt/first _files'
ask 'USERSET=1; EXPORTED=changed'
touch $home/go
wait_settled
check 'added; print $FROM_INC ${GONE-unset} ${+aliases[gone]} $EXPORTED' $'added\ntwo unset 0 changed'
check 'print ${path[1]:t} $path[2] $path[-1]' 'bin /opt/first /opt/last'
close_shell

# A different starting PATH is kept and merged.
rm $home/go
PATH="/opt/extra:$PATH" open_shell
check 'print $path[2] ${path[(Ie)/opt/extra]} $path[-1]' '/opt/first 3 /opt/last'
close_shell
touch $home/go

# Editing a startup file makes the next launch wait for fresh results.
print 'export EDITED=yes' >> $home/.zshrc
open_shell
check 'print $EDITED' yes
close_shell

# The setting restores loading in the shell itself.
print 'NEXT_LOAD_BACKGROUND=0' >> $home/.nextrc
open_shell
check 'print $_tbg_on $EDITED' '0 yes'
close_shell

# Ctrl-C stops waiting for a startup file that never finishes.
fresh stuck
print 'sleep 5' > $home/.zshrc
open_shell
zpty -w -n sh 'print ran > $HOME/ran'$'\r'
await '[[ $screen == *"Loading startup files"* ]]'
zpty -w -n sh $'\x03'
zselect -t 30 || true
check 'print $_tbg_cold' 0
close_shell

# A startup file that exits does not block the shell.
fresh quits
print 'exit 1' > $home/.zshrc
open_shell
check 'print alive' alive
close_shell


# Bash settings load in the background too.
fresh bash
print 'export FROM_BASH=1; alias b="print bee"' > $home/.bashrc
open_shell
check 'b; print $FROM_BASH' $'bee\n1'
close_shell

print 'Background startup checks passed'
