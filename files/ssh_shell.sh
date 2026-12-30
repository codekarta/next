# Runs on the remote host under /bin/sh. @TOKEN@ is replaced before sending.
# Loads the user's own startup files, then adds helpers for this session only.
shell=${SHELL:-/bin/sh}
case $shell in
  */bash|*/zsh) ;;
  *) exec "$shell" -l ;;
esac
[ -x "$shell" ] || exec "$shell" -l
d=$(mktemp -d "${TMPDIR:-/tmp}/next.XXXXXX" 2>/dev/null) || exec "$shell" -l
export _NEXT_DIR=$d

cat > "$d/helpers" <<'HELPERS'
_next_hex() {
  _next_h=$(printf '%s' "$1" | od -An -v -tx1 | tr -d ' \n')
}
_next_sig() {
  _next_hex "$2"
  printf '\033]3008;start=next-ssh;op=%s;token=@TOKEN@;path=%s\033\\' "$1" "$_next_h"
}
_next_unhex() {
  _next_s=$1
  _next_e=
  while [ -n "$_next_s" ]; do
    _next_r=${_next_s#??}
    _next_p=${_next_s%"$_next_r"}
    case $_next_p in
      [0-9a-f][0-9a-f]) ;;
      *) return 1 ;;
    esac
    _next_e="$_next_e\\0$(printf '%o' "0x$_next_p")"
    _next_s=$_next_r
  done
  _next_out=$(printf '%b.' "$_next_e")
  _next_out=${_next_out%.}
}
# Waits for Next's answer, then changes folder when one was chosen.
_next_wait() {
  _next_sig "$1" "$2"
  _next_dest=
  while IFS= read -rs _next_line; do
    case $_next_line in
      *"next-ssh:@TOKEN@:"*)
        _next_dest=${_next_line##*next-ssh:@TOKEN@:}
        break ;;
    esac
  done
  if [ -n "$_next_dest" ] && _next_unhex "$_next_dest"; then
    builtin cd -- "$_next_out"
  fi
  return 0
}
_next_toggle() { _next_wait wait "$PWD"; }
# Newer shells stay at their prompt while files mode is open, so a lost answer
# can never leave the shell stuck. Next sends a folder only when one was chosen.
_next_free=
_next_open() {
  if [ -n "$_next_free" ]; then _next_sig browse "$1"; else _next_wait open "$1"; fi
}
_next_go() {
  if [ -n "$1" ] && _next_unhex "$1"; then builtin cd -- "$_next_out"; fi
  _next_sig idle "$PWD"
}
if ! command -v files >/dev/null 2>&1; then
  files() {
    if [ "$#" -gt 1 ]; then echo 'Usage: files [directory]' >&2; return 2; fi
    _next_dir=$PWD
    if [ "$#" -eq 1 ]; then
      _next_dir=$(builtin cd -- "$1" 2>/dev/null && pwd) || { echo "No such folder: $1" >&2; return 1; }
    fi
    _next_open "$_next_dir"
  }
fi
HELPERS

case $shell in
*/bash)
  cat > "$d/rc" <<'RC'
[ -r /etc/profile ] && . /etc/profile
for _next_f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
  if [ -r "$_next_f" ]; then . "$_next_f"; break; fi
done
. "$_NEXT_DIR/helpers"
command rm -rf -- "$_NEXT_DIR"
unset _NEXT_DIR _next_f
# Runs first in PROMPT_COMMAND to keep the command's exit status.
_next_status() { _next_code=$?; return $_next_code; }
_next_prompt() {
  local _next_rc=$?
  # Report how the last command ended. History tells a new command from an empty Enter.
  local _next_now
  _next_now=$(HISTTIMEFORMAT= builtin history 1)
  if [ -n "$_next_seen" ] && [ "$_next_now" != "$_next_last" ]; then
    printf '\033]133;D;%d\033\\' "${_next_code:-$_next_rc}"
  fi
  _next_seen=1
  _next_last=$_next_now
  _next_sig idle "$PWD"
  # Marks the prompt so Next can draw a divider above it.
  case $PS1 in
    *'133;A'*) ;;
    *) PS1='\[\033]133;A\033\\\]'$PS1 ;;
  esac
  return $_next_rc
}
if [[ $(declare -p PROMPT_COMMAND 2>/dev/null) == "declare -a"* ]]; then
  PROMPT_COMMAND=(_next_status "${PROMPT_COMMAND[@]}" _next_prompt)
else
  PROMPT_COMMAND="_next_status
${PROMPT_COMMAND:+$PROMPT_COMMAND
}_next_prompt"
fi
PS0="${PS0-}\033]3008;start=next-ssh;op=busy;token=@TOKEN@\033\\\\"
if (( BASH_VERSINFO[0] >= 4 )); then
  if [[ -t 0 && -t 1 ]]; then
    _next_toggle() { _next_sig ready "$PWD"; }
    # The folder follows the key at once and ends with `;`.
    _next_jump() {
      local _next_in=
      IFS= builtin read -rs -t 5 -d ';' _next_in || _next_in=
      _next_go "$_next_in"
    }
    if bind -x '"\e[9999~": _next_toggle' 2>/dev/null && bind -x '"\e[9998~": _next_jump' 2>/dev/null; then
      _next_free=1
    else
      _next_toggle() { _next_wait wait "$PWD"; }
    fi
  fi
else
  bind '"\e[9999~": "\C-a\C-k _next_toggle\C-m"' 2>/dev/null
fi
RC
  exec "$shell" --rcfile "$d/rc" -i
  ;;
*)
  export _NEXT_ZDOT=${ZDOTDIR-$HOME}
  export _NEXT_ZSET=${ZDOTDIR+1}
  for f in .zshenv .zprofile .zshrc .zlogin; do
    cat > "$d/$f" <<RC
if [ -n "\$_NEXT_ZSET" ]; then ZDOTDIR=\$_NEXT_ZDOT; else unset ZDOTDIR; fi
[ -r "\${ZDOTDIR:-\$HOME}/$f" ] && . "\${ZDOTDIR:-\$HOME}/$f"
_NEXT_ZDOT=\${ZDOTDIR:-\$HOME}
_NEXT_ZSET=\${ZDOTDIR+1}
ZDOTDIR=\$_NEXT_DIR
RC
  done
  cat >> "$d/.zlogin" <<'RC'
if [ -n "$_NEXT_ZSET" ]; then ZDOTDIR=$_NEXT_ZDOT; else unset ZDOTDIR; fi
# /etc/zshrc may have placed the history file in the temporary folder.
if [ "${HISTFILE#"$_NEXT_DIR"/}" != "$HISTFILE" ]; then HISTFILE=${ZDOTDIR:-$HOME}/${HISTFILE##*/}; fi
. "$_NEXT_DIR/helpers"
command rm -rf -- "$_NEXT_DIR"
unset _NEXT_DIR _NEXT_ZDOT _NEXT_ZSET
_next_precmd() {
  local _next_rc=$?
  if [ -n "$_next_ran" ]; then
    printf '\033]133;D;%d\033\\' "$_next_rc"
    _next_ran=
  fi
  _next_sig idle "$PWD"
  # Marks the prompt so Next can draw a divider above it.
  [[ $PROMPT == *'133;A'* ]] || PROMPT=$'%{\e]133;A\e\\%}'$PROMPT
  return $_next_rc
}
_next_preexec() { _next_ran=1; _next_sig busy ""; }
precmd_functions+=(_next_precmd)
preexec_functions+=(_next_preexec)
_next_widget() {
  emulate -L zsh
  _next_sig ready "$PWD"
  return 0
}
# The folder follows the key at once and ends with `;`.
_next_jump() {
  emulate -L zsh
  local ch dest=
  while read -rk1 -t 5 ch; do
    [[ $ch == ';' ]] && break
    dest+=$ch
  done
  [[ $ch == ';' ]] || dest=
  _next_go "$dest"
  zle reset-prompt
  return 0
}
zle -N _next_widget
zle -N _next_jump
for _next_m in emacs viins vicmd; do
  bindkey -M "$_next_m" '\e[9999~' _next_widget
  bindkey -M "$_next_m" '\e[9998~' _next_jump
done
unset _next_m
[[ -t 0 && -t 2 ]] && _next_free=1
RC
  ZDOTDIR=$d exec "$shell" -l
  ;;
esac
