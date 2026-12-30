# Runs the daily update check in the background and reports the result at the prompt.
# Loaded only by installed copies, which ship the `update` script.

zmodload zsh/datetime
autoload -Uz is-at-least

typeset -g _terminal_update_dir=${TERMINAL_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/next-terminal}/update
typeset -g _terminal_update_conf=${XDG_CONFIG_HOME:-$HOME/.config}/next-terminal/auto-update
typeset -g _terminal_update_running=${TERMINAL_VERSION:-}
typeset -gi _terminal_update_fd=-1 _terminal_update_due=0

_terminal_update_read() {
  REPLY=''
  [[ -r $1 ]] || return 0
  { REPLY=$(<"$1") } 2>/dev/null
  return 0
}

_terminal_update_write() {
  { builtin print -r -- "$2" > "$_terminal_update_dir/$1" } 2>/dev/null
  return 0
}

# True when $1 is a later version than $2.
_terminal_update_newer() {
  [[ $1 == <->.<->.<-> && $2 == <->.<->.<-> && $1 != "$2" ]] && is-at-least "$2" "$1"
}

_terminal_update_read "$_terminal_root/VERSION"
[[ -n $_terminal_update_running ]] || _terminal_update_running=$REPLY

# Sets REPLY to a notice nobody has seen yet, and marks it seen.
_terminal_update_notice() {
  emulate -L zsh
  local key text
  _terminal_update_read "$_terminal_root/VERSION"
  if _terminal_update_newer "$REPLY" "$_terminal_update_running"; then
    key="installed $REPLY"
    text="%F{green}Next $REPLY is installed.%f Restart Next to use it."
  else
    _terminal_update_read "$_terminal_update_conf"
    [[ $REPLY != off ]] || return 1
    _terminal_update_read "$_terminal_update_dir/available"
    _terminal_update_newer "$REPLY" "$_terminal_update_running" || return 1
    key="available $REPLY"
    text="%F{yellow}Next $REPLY is available.%f Run %Bnext --update%b to install it."
  fi
  _terminal_update_read "$_terminal_update_dir/shown"
  [[ $REPLY != "$key" ]] || return 1
  _terminal_update_write shown "$key"
  REPLY=$text
}

_terminal_update_close() {
  (( _terminal_update_fd >= 0 )) || return 0
  zle -F $_terminal_update_fd 2>/dev/null
  builtin exec {_terminal_update_fd}<&-
  _terminal_update_fd=-1
  _terminal_update_due=0
}

# Shows the result as soon as the check ends, while the prompt waits.
_terminal_update_ready() {
  local msg
  builtin read -r -u $_terminal_update_fd msg
  _terminal_update_close
  # A line here would shift a clickable listing, so wait for a later prompt.
  (( ! $#_rows && ! ${_menu_open:-0} )) || return 0
  if _terminal_update_notice; then
    zle -I
    builtin print -P -- "$REPLY"
  fi
  return 0
}

_terminal_update_start() {
  emulate -L zsh
  (( _terminal_update_fd < 0 && EPOCHSECONDS >= _terminal_update_due )) || return 0
  _terminal_update_read "$_terminal_update_dir/next-check"
  if [[ $REPLY == <-> ]] && (( REPLY > EPOCHSECONDS && REPLY <= EPOCHSECONDS + 86400 )); then
    _terminal_update_due=$REPLY
    return 0
  fi
  _terminal_update_due=$(( EPOCHSECONDS + 3600 ))
  _terminal_update_read "$_terminal_update_conf"
  [[ $REPLY != off ]] || return 0
  [[ -d $_terminal_update_dir ]] || command mkdir -p "$_terminal_update_dir" 2>/dev/null || return 0
  # Claim this check so other tabs do not start one too.
  _terminal_update_write next-check $_terminal_update_due
  exec {_terminal_update_fd}< <(
    # Keep going if this shell closes.
    builtin trap '' HUP INT PIPE
    builtin cd /
    /bin/sh "$_terminal_root/update" auto </dev/null >"$_terminal_update_dir/log" 2>&1
    builtin print -r -- done
  )
  zle -F -w $_terminal_update_fd _terminal_update_ready
}

# Called before each prompt.
_terminal_update_precmd() {
  _terminal_update_start
  (( $#_rows == 0 )) || return 0
  ! _terminal_update_notice || builtin print -P -- "$REPLY"
  return 0
}

zle -N _terminal_update_ready
