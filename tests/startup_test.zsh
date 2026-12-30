#!/bin/zsh
# Checks how personal startup files are loaded, using a throwaway HOME.
set -eu
root=${0:A:h:h}
tmp=$(mktemp -d)
tmp=${tmp:A}
trap 'rm -rf "$tmp"' EXIT
trap 'print -u2 "startup_test.zsh:$LINENO failed"' ZERR
unset ZDOTDIR TERMINAL_ZDOTDIR TERMINAL_NORC TERMINAL_NATIVE TERMINAL_OPEN_FILES NEXT_LOAD_SHELL_RC NEXT_LOAD_BASH_RC

# Starts an interactive Next shell in $home and runs $1 there.
run() {
  HOME=$home ZDOTDIR=$root/shell /bin/zsh -i -c "$1" </dev/null 2>"$tmp/err"
}
fresh() {
  home=$tmp/$1
  mkdir -p "$home"
}
expect() {
  local got
  got=$(run "$1") || true
  if [[ $got != "$2" ]]; then
    print -u2 -- "$1 => [$got], wanted [$2]"
    cat "$tmp/err" >&2
    return 1
  fi
}

fresh zsh
print 'ORDER+=env,; export FROM_ENV=1' > $home/.zshenv
print 'ORDER+=profile,' > $home/.zprofile
cat > $home/.zshrc <<'EOF'
ORDER+=rc,
typeset GLOBAL_VAR=kept
alias hello='echo hi'
alias ls='ls -G'
alias grep='grep --color=auto'
alias rm='rm -i'
alias -g G='| cat'
PROMPT='mine> '
RPROMPT=right
HISTFILE=$HOME/.zsh_history
precmd() { PROMPT='theme> ' }
_theme() { PROMPT='theme2> ' }
precmd_functions+=(_theme)
bindkey -v
bindkey -M emacs '^Xz' clear-screen
zle-line-init() { : }
setopt ksharrays shwordsplit promptsubst
EOF
print 'ORDER+=login,' > $home/.zlogin
print 'export FROM_BASH=1' > $home/.bashrc
cat > $home/.nextrc <<'EOF'
ORDER+=next,
alias jq=cat
alias hello='echo next'
_late() { PROMPT='late> ' }
precmd_functions+=(_late)
bindkey $'\e[>' undefined-key
bindkey '^N' down-history
EOF

expect 'print $ORDER' 'env,profile,rc,login,next,'
[[ ! -s $tmp/err ]] || { cat "$tmp/err" >&2; false }
expect 'print $FROM_ENV $GLOBAL_VAR ${FROM_BASH:-none}' '1 kept none'
expect 'print -r -- $aliases[hello] $aliases[jq] $aliases[grep] $aliases[rm] $galiases[G]' 'echo next cat bgrep rm -i | cat'
expect 'print ${+aliases[ls]} ${+functions[ls]}' '0 1'
expect 'builtin cd $HOME; for h in $precmd_functions; do $h >/dev/null; done; print -r -- "$PROMPT|$RPROMPT"' '%F{cyan}~%f%F{green}>%f |'
expect 'print ${+functions[_terminal_user_precmd]} $precmd_functions[-1] ${options[promptsubst]} ${options[ksharrays]}' '1 _terminal_precmd off off'
expect 'print ${HISTFILE:t} ${+ZDOTDIR} ${path[1]:t}' '.terminal_history 0 bin'
expect 'bindkey -lL main; bindkey "^Xz"; bindkey "\e[>"' $'bindkey -A emacs main\n"^Xz" clear-screen\n"^[[>" _item_click'
expect 'print ${+widgets[_terminal_user_zle-line-init]}' 1
expect 'print $_menu_fallback[_menu_next_3]; bindkey "^N"' $'down-history\n"^N" _menu_next_3'

TERMINAL_NORC=1 expect 'print ${ORDER:-none} $aliases[jq]' 'none bjq'
NEXT_LOAD_SHELL_RC=0 expect 'print $ORDER' 'next,'
NEXT_LOAD_BASH_RC=1 expect 'print $FROM_BASH' 1
print 'export NEXT_LOAD_SHELL_RC="off"  # keep it clean' >> $home/.nextrc
expect 'print $ORDER' 'next,'

# An error in one file does not stop startup.
fresh broken
print 'print ${MISSING?missing}' > $home/.zprofile
print 'if then' > $home/.zshrc
print 'OK=yes; set -e; false' > $home/.nextrc
expect 'print $OK ${+functions[files]}' 'yes 1'

# A custom ZDOTDIR is honored and kept.
fresh custom
mkdir $home/conf
print 'WHERE=custom' > $home/conf/.zshrc
TERMINAL_ZDOTDIR=$home/conf expect 'print $WHERE ${ZDOTDIR:t}' 'custom conf'

# Completions from the user's files are kept.
fresh comp
print 'autoload -Uz compinit; compinit -i -d $HOME/dump; compdef _files mycmd' > $home/.zshrc
expect 'print $_comps[mycmd]' _files

# Without a .zshrc, bash settings are imported.
fresh bash
cat > $home/.bash_profile <<'EOF'
export FROM_PROFILE='two words'
export MULTI=$'a\nb'
export PATH="/opt/from-bash:$PATH"
export PS1='bash$ '
export HISTFILE=$HOME/.bash_history
COUNT=$(( ${COUNT:-0} + 1 )); export COUNT
if [ -f ~/.bashrc ]; then . ~/.bashrc; fi
EOF
cat > $home/.bashrc <<'EOF'
case $- in *i*) ;; *) return;; esac
shopt -s histappend
export COUNT=$(( ${COUNT:-0} + 1 ))
export FROM_RC=1 NEXT_TELEMETRY_DISABLED=1
NOT_EXPORTED=1
alias quote="echo 'it''s' \"x\""
alias ls='ls --color=auto'
myfn() { : }
trap 'true' EXIT
EOF
expect 'print -r -- "$FROM_PROFILE|$MULTI|$FROM_RC|$COUNT|${NOT_EXPORTED:-}"' $'two words|a\nb|1|2|'
expect 'print $NEXT_TELEMETRY_DISABLED' 1
expect 'print -r -- $aliases[quote]' "echo 'it''s' \"x\""
expect 'print ${path[(Ie)/opt/from-bash]} ${+aliases[ls]} ${HISTFILE:t}' '2 0 .terminal_history'
[[ ! -s $tmp/err ]] || { cat "$tmp/err" >&2; false }
print 'NEXT_LOAD_BASH_RC=0' > $home/.nextrc
expect 'print ${FROM_RC:-none}' none

# A profile that ignores .bashrc still gets both.
fresh both
print 'export A1=1' > $home/.profile
print 'export A2=2' > $home/.bashrc
expect 'print $A1$A2' 12

fresh empty
expect 'print ${+functions[files]}' 1
[[ ! -s $tmp/err ]] || { cat "$tmp/err" >&2; false }

# Clicks at the prompt never ring the bell, and still move the cursor.
zmodload zsh/zpty zsh/zselect zsh/datetime
fresh clicks
print '_probe() { print -r -- "C$CURSOR" >> $HOME/probe }; zle -N _probe; bindkey "^Xq" _probe' > $home/.nextrc
zpty -b clicks "cd ${(q)home}; stty rows 30 cols 100; TERM=xterm-256color HOME=${(q)home} ZDOTDIR=${(q)root}/shell TERMINAL_NATIVE=1 /bin/zsh -i"
# Collects output until the shell has printed $1, or the probe file has $2 lines.
await() {
  local chunk
  local -F end=$(( EPOCHREALTIME + 10 ))
  while (( EPOCHREALTIME < end )); do
    if zpty -r clicks chunk; then screen+=$chunk; else zselect -t 1 || true; fi
    if [[ -n $1 ]]; then
      if [[ $screen == *"$1"* ]]; then return 0; fi
    elif [[ -s $home/probe ]] && (( $(wc -l < $home/probe) >= $2 )); then
      while zpty -r clicks chunk || break; do screen+=$chunk; done
      return 0
    fi
  done
  print -u2 -- "timed out: ${(V)screen}"
  return 1
}
screen=''
await $'\e[?2004h'
# The native window gets a prompt mark for its command dividers.
[[ $screen == *$'\e]133;A\e\\'* ]]
[[ $screen == *'press Enter to see commands and shortcuts.'* ]]
screen=''
# Empty line, a release, a middle click, and a malformed item click.
zpty -w -n clicks $'\e[<0;50;20M\e[5;3R\e[<0;50;20m\e[<1;50;20M\e[>x\x18q'
# Type "abcd", click above the line (start), then click two cells in.
zpty -w -n clicks $'abcd\e[<0;50;2M\e[5;7R\x18q\e[<0;5;5M\e[5;3R\x18q'
await '' 3
[[ $screen == *$'\e[6n'* && $screen != *$'\a'* ]]
# Ctrl-L clears the screen and marks the redrawn prompt again.
screen=''
zpty -w -n clicks $'\x0c'
await $'\e[2J'
await $'\e]133;A\e\\'
# Each finished command reports its exit status once.
screen=''
zpty -w -n clicks $'\x15(exit 3)\r\rtrue\r'
await $'\e]133;D;0\e\\'
zpty -d clicks
rest=${screen#*$'\e]133;D;3\e\\'}
[[ $rest != "$screen" && $rest != *$'\e]133;D;3'* ]]
[[ $(< $home/probe) == $'C0\nC0\nC2' ]]

print 'Startup checks passed'
