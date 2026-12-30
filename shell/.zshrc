# ZDOTDIR is the shell/ folder inside the project root.
typeset -g _terminal_root=${ZDOTDIR:h}
unset ZDOTDIR
builtin source "$_terminal_root/shell/startup.zsh"
local root=$_terminal_root
path=("$root/.blood/bin" $path)
(( ! _terminal_loaded )) || typeset -gU path
while read -r short tool; do
  if (( $+commands[$tool] )); then
    alias "$short=$tool"
    [[ $tool == bawk2 ]] && alias bawk=bawk2
    [[ $tool == bsqlite ]] && alias sqlite=bsqlite
  fi
done < <("$root/.blood/names")
unset root short tool

export CLICOLOR=1
export TERMINAL_ROOT=$_terminal_root
PROMPT='%F{cyan}%~%f%F{green}>%f '
HISTFILE=$HOME/.terminal_history
HISTSIZE=5000
SAVEHIST=5000
setopt hist_ignore_dups auto_cd
autoload -Uz compinit
# -D skipped the dump and rebuilt completions on every launch.
if (( _terminal_loaded && ${+_comps} )); then
  : # Keep the completions the user's own startup files set up.
elif (( _terminal_loaded )) && [[ "${(j.:.)fpath}" != "${(j.:.)_terminal_fpath}" ]]; then
  compinit -i -d "${TERMINAL_CACHE:-$_terminal_root/.blood}/zcompdump-user"
else
  compinit -C -i -d "${TERMINAL_CACHE:-$_terminal_root/.blood}/zcompdump"
fi
zstyle ':completion:*' matcher-list '' 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' list-colors 'di=36' 'ex=32'
zstyle ':completion:*:*:cd:*' file-patterns '*(-/):directories'
zstyle ':completion:*:*:(cat|cats|open|edit):*' file-patterns '*(-.):files' '*(-/):directories'

builtin source "$_terminal_root/shell/suggest.zsh"
# Zsh rings the bell when a widget fails, which flashes the window.
# A click that has nothing to do, or lands at the start of the line, is not an error.
_mouse() {
  _handle_mouse || builtin true
}
_handle_mouse() {
  _menu_close
  local event='' ch report=''
  while read -rk1 -t 0.1 ch; do
    [[ $ch == [Mm] ]] && break
    event+=$ch
  done
  [[ $TERMINAL_NATIVE == 1 ]] || _disable_click
  [[ $ch == M && $event == '0;'* ]] || return
  local -a point=( ${(s:;:)event} )
  # Query the live cursor so wrapped lines and scrollback need no row cache.
  print -n $'\e[6n'
  while read -rk1 -t 0.1 ch; do
    [[ $ch == R ]] && break
    report+=$ch
  done
  [[ $ch == R && $report == $'\e['<->';'<-> && $point[2] == <-> && $point[3] == <-> ]] || return
  local row=${report[3,-1]}
  local col=${row#*;}
  row=${row%;*}
  local -i delta=$(( row - point[3] - (CURSOR + _prompt_width) / COLUMNS ))
  local -a spans
  if (( delta == 0 )); then
    spans=("${_crumbs[@]}")
  elif (( delta > 0 && delta <= $#_rows )); then
    spans=( ${=_rows[-$delta]} )
  fi
  local span
  for span in "${spans[@]}"; do
    local -a hit=( ${(s.:.)span} )
    if (( point[2] >= hit[1] && point[2] <= hit[2] )); then
      _visit "$hit[3]"
      return
    fi
  done
  local -i target=$(( CURSOR + (point[3]-row)*COLUMNS + point[2]-col ))
  (( CURSOR = target < 0 ? 0 : target > $#BUFFER ? $#BUFFER : target ))
}
_enable_click() { print -n $'\e[?9h\e[?1006h' }
_disable_click() { print -n $'\e[?1006l\e[?9l' }
zle-line-init() {
  _menu_reset
  _suggest_hist=$HISTNO
  (( ! ${+widgets[_terminal_user_zle-line-init]} )) || zle _terminal_user_zle-line-init -Nw -- "$@"
  if [[ $TERMINAL_NATIVE == 1 ]]; then
    _enable_click
  fi
}
zle-line-finish() {
  (( ! ${_tbg_cold:-0} )) || [[ -z $BUFFER ]] || _tbg_wait
  (( ! ${+widgets[_terminal_user_zle-line-finish]} )) || zle _terminal_user_zle-line-finish -Nw -- "$@"
  _menu_reset; _disable_click
}
_terminal_add_widget zle-line-init
_terminal_add_widget zle-line-finish
zle -N zle-line-pre-redraw _suggest
zle -N _mouse
zle -N _enable_click
bindkey -e
bindkey '^G' _enable_click
bindkey '^I' _accept_path
_menu_bind
bindkey $'\e[<' _mouse
zle_highlight+=(postdisplay:fg=8)
builtin source "$_terminal_root/shell/navigation.zsh"
open() {
  if (( $# != 1 )); then
    print -u2 'Usage: open <file>'
    return 2
  fi
  "$_terminal_root/.blood/bin/view" "$1"
}
edit() { open "$@" }
cats() { "$_terminal_root/.blood/bin/cats" "$@" }
help() { "$_terminal_root/.blood/bin/view" --next-help "$@" }
# Points to `help` once per launch of Next.
_terminal_help_hint() {
  emulate -L zsh
  [[ -o interactive && -t 0 && -t 1 && -z ${TERMINAL_OPEN_FILES:-} ]] || return 0
  REPLY=${NEXT_HELP_HINT:-1}
  (( ! _terminal_load )) || _terminal_setting NEXT_HELP_HINT 1
  _terminal_on "$REPLY" || return 0
  local seen=${TERMINAL_CACHE:-$_terminal_root/.blood}/help-hint
  if [[ -n ${TERMINAL_LAUNCH:-} ]]; then
    [[ -r $seen && $(<"$seen") == "$TERMINAL_LAUNCH" ]] && return 0
    { print -r -- "$TERMINAL_LAUNCH" > "$seen" } 2>/dev/null
  fi
  print -P '%F{8}Type %Bhelp%b%F{8} and press Enter to see commands and shortcuts.%f'
}
files() {
  emulate -L zsh
  local dest_file dest rc
  dest_file=$(mktemp)
  FILES_CD_FILE=$dest_file TERMINAL_ROOT=$_terminal_root "$_terminal_root/.blood/bin/files" "$@"
  rc=$?
  dest=$(<"$dest_file")
  rm -f "$dest_file"
  (( rc == 0 )) || return $rc
  [[ -n $dest && -d $dest ]] && builtin cd -- "$dest"
}

# Shares the login with `files` mode. `command ssh` skips this layer.
ssh() {
  emulate -L zsh
  local bin=$_terminal_root/.blood/bin/files
  if [[ $TERMINAL_SSH != 1 || ! -t 0 || ! -t 1 || ! -x $bin ]]; then
    command ssh "$@"
    return
  fi
  local plan rc
  local -a wrapped
  plan=$(mktemp) || { command ssh "$@"; return }
  if TERMINAL_ROOT=$_terminal_root "$bin" --ssh-begin "$plan" "$@"; then
    wrapped=("${(@0)$(<"$plan")}")
    wrapped[-1]=()
  fi
  rm -f "$plan"
  if (( $#wrapped < 2 )); then
    command ssh "$@"
    return
  fi
  {
    command ssh "${(@)wrapped[2,-1]}"
    rc=$?
  } always {
    "$bin" --ssh-end "$wrapped[1]"
  }
  return $rc
}

# Next marks its own prompts, so skip the copy that split panes would load.
[[ ${TERMINAL_NATIVE:-} != 1 ]] || typeset -g __BLOOD_TERM_INTEGRATION=1

if (( _terminal_load )); then
  _terminal_restore_aliases
  if [[ -r $_terminal_rc ]]; then
    { builtin source "$_terminal_rc" } always { TRY_BLOCK_ERROR=0 }
    _terminal_reset_options
  fi
  _terminal_claim
fi

# Inside Next, `next` must not start the bare window binary that is on PATH.
if [[ -f $_terminal_root/next ]]; then
  unalias next 2>/dev/null || true
  function next {
    if [[ ${1:-} == (--window|-w|--version|-V|--help|-h) ]]; then
      "$_terminal_root/next" "$@"
    elif [[ ${1:-} == (--check-update|--update|--auto-update) ]]; then
      "$_terminal_root/next" "$@"
      local rc=$?
      (( ! ${+_terminal_update_due} )) || _terminal_update_due=0
      return $rc
    else
      print "You are already in Next. Use 'next --window' to open another window."
    fi
  }
fi

# A split opened from the `files` toolbar starts in `files`, in the same folder.
if [[ -n ${TERMINAL_OPEN_FILES:-} ]]; then
  typeset -g _open_files_dir=$TERMINAL_OPEN_FILES
  unset TERMINAL_OPEN_FILES
  _open_files_once() {
    precmd_functions=(${precmd_functions:#_open_files_once})
    # Keep the path as it was shown, even when it goes through a symlink.
    [[ -d $_open_files_dir ]] && builtin cd -L -- "$_open_files_dir" 2>/dev/null
    unset _open_files_dir
    files "$PWD"
    _location
  }
  precmd_functions+=(_open_files_once)
fi

builtin source "$_terminal_root/shell/assistant.zsh"

_terminal_help_hint

if [[ -o interactive && -t 0 && -t 1 && -f $_terminal_root/update && -f $_terminal_root/VERSION && -r $_terminal_root/shell/update.zsh ]]; then
  builtin source "$_terminal_root/shell/update.zsh"
fi
