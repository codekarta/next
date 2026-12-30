# Loads personal startup files around Next's own setup.
# Order: the user's Zsh files (or bash import), Next's setup, ~/.nextrc.
# User files are sourced at the top level so `typeset` stays global.

zmodload zsh/parameter zsh/zleparameter 2>/dev/null

typeset -g _terminal_rc=${HOME:-}/.nextrc _terminal_mode=off _terminal_bash=off
typeset -gi _terminal_load=0 _terminal_loaded=0
typeset -ga _terminal_fpath=("${fpath[@]}")
typeset -gA _terminal_aliases _terminal_galiases _terminal_saliases

# Reads a `NAME=value` line from ~/.nextrc before that file runs.
# A value already in the environment wins. Sets REPLY.
_terminal_setting() {
  emulate -L zsh
  setopt extendedglob
  local name=$1 line value
  REPLY=${(P)name:-}
  [[ -z $REPLY ]] || return 0
  REPLY=$2
  [[ -r $_terminal_rc ]] || return 0
  for line in "${(@f)$(<$_terminal_rc)}"; do
    line=${line##[[:space:]]#}
    line=${line#export[[:space:]]##}
    [[ $line == "$name="* ]] || continue
    value=${${line#*=}%%[[:space:]#\;]*}
    value=${${value#[\'\"]}%[\'\"]}
    [[ -z $value ]] || REPLY=$value
  done
}

_terminal_on() {
  [[ ${(L)1} == (1|on|true|yes) ]]
}

# Undo options that would change how Next's own functions behave.
_terminal_reset_options() {
  builtin setopt noerrexit noerrreturn unset noksharrays 2>/dev/null
  local _terminal_opt
  for _terminal_opt in kshglob kshautoload kshzerosubscript \
      shwordsplit shglob shfileexpansion shnullcmd shoptionletters \
      cshnullglob cshjunkiequotes globsubst nullglob rcquotes rcexpandparam \
      ignorebraces ignoreclosebraces posixbuiltins posixidentifiers posixtraps \
      posixaliases posixstrings bashrematch warncreateglobal warnnestedvar \
      promptsubst promptbang xtrace verbose; do
    builtin unsetopt $_terminal_opt 2>/dev/null
  done
  builtin setopt glob multibyte aliases functionargzero promptpercent shortloops bareglobqual multios equals 2>/dev/null
  return 0
}

# Runs the bash startup files in a separate bash and copies the exported
# variables and aliases they set into this shell.
_terminal_import_bash() {
  emulate -L zsh
  setopt extendedglob
  local _tb_bash=${commands[bash]:-/bin/bash} _tb_profile='' _tb_rc='' _tb_f _tb_dir
  local _tb_kind _tb_name _tb_value
  [[ -x $_tb_bash ]] || return 0
  for _tb_f in .bash_profile .bash_login .profile; do
    if [[ -r $HOME/$_tb_f ]]; then _tb_profile=$HOME/$_tb_f; break; fi
  done
  # Most profiles source .bashrc themselves; load it only when they do not.
  if [[ -r $HOME/.bashrc ]]; then
    _tb_rc=$HOME/.bashrc
    if [[ -n $_tb_profile && "$(<$_tb_profile)" == *bashrc* ]]; then _tb_rc=''; fi
  fi
  [[ -n $_tb_profile || -n $_tb_rc ]] || return 0
  _tb_dir=$(command mktemp -d "${TMPDIR:-/tmp}/next-bash.XXXXXX") || return 0

  {
    print -r -- "_next_out=${(q)_tb_dir}/out _next_profile=${(q)_tb_profile} _next_rc=${(q)_tb_rc}"
    command cat <<'BASH'
set +m
_next_q="'"
_next_esc="'\\''"
_next_dump() {
  local _next_v _next_line
  for _next_v in $(compgen -e); do
    [ -n "${!_next_v+x}" ] || continue
    builtin printf '%sE\0%s\0%s\0' "$1" "$_next_v" "${!_next_v}"
  done
  for _next_v in $(compgen -a); do
    _next_line=$(builtin alias -- "$_next_v")
    _next_line=${_next_line#*=}
    _next_line=${_next_line#"$_next_q"}
    _next_line=${_next_line%"$_next_q"}
    _next_line=${_next_line//"$_next_esc"/$_next_q}
    builtin printf '%sA\0%s\0%s\0' "$1" "$_next_v" "$_next_line"
  done
}
_next_dump b >> "$_next_out"
_next_finish() {
  builtin trap - EXIT
  set +eu
  IFS=$' \t\n'
  _next_dump a >> "$_next_out"
  builtin printf 'Z\0\0\0' >> "$_next_out"
}
trap _next_finish EXIT
[ -n "$_next_profile" ] && . "$_next_profile"
[ -n "$_next_rc" ] && . "$_next_rc"
_next_finish
builtin exit 0
BASH
  } > "$_tb_dir/rc"
  # -i keeps the usual `case $- in *i*)` guard in .bashrc happy.
  BASH_ENV= "$_tb_bash" --noprofile --noediting --rcfile "$_tb_dir/rc" -i </dev/null >/dev/null 2>&1

  local -A _tb_be _tb_ba _tb_ae _tb_aa
  local -i _tb_done=0
  while IFS= read -r -d '' _tb_kind && IFS= read -r -d '' _tb_name && IFS= read -r -d '' _tb_value; do
    case $_tb_kind in
      bE) _tb_be[$_tb_name]=$_tb_value ;;
      bA) _tb_ba[$_tb_name]=$_tb_value ;;
      aE) _tb_ae[$_tb_name]=$_tb_value ;;
      aA) _tb_aa[$_tb_name]=$_tb_value ;;
      Z) _tb_done=1 ;;
    esac
  done < "$_tb_dir/out"
  command rm -rf -- "$_tb_dir"
  (( _tb_done )) || return 0

  for _tb_name in "${(@k)_tb_ae}"; do
    _tb_value=${_tb_ae[$_tb_name]}
    (( ${+_tb_be[$_tb_name]} )) && [[ ${_tb_ae[$_tb_name]} == "${_tb_be[$_tb_name]}" ]] && continue
    [[ $_tb_name == [A-Za-z_][A-Za-z0-9_]# ]] || continue
    case $_tb_name in
      PWD|OLDPWD|SHLVL|_|HOME|SHELL|TERM|TERM_PROGRAM*|COLUMNS|LINES|ZDOTDIR|IFS|CDPATH|FPATH|MAILCHECK|INPUTRC|HIST*|PS[0-4]|PROMPT*|BASH*|SHELLOPTS|TERMINAL_*|BTERM_*|NEXT_LOAD_*|_next_*|_terminal_*|_tb_*|path|fpath|cdpath|manpath|status|argv|options|aliases|functions|commands|parameters|signals) continue ;;
    esac
    [[ ${parameters[$_tb_name]:-} == *(readonly|special)* && $_tb_name != (PATH|MANPATH|LANG|LC_*|MAIL|MAILPATH|LOGNAME|WORDCHARS) ]] && continue
    builtin export "$_tb_name=$_tb_value" 2>/dev/null
  done
  for _tb_name in "${(@k)_tb_aa}"; do
    _tb_value=${_tb_aa[$_tb_name]}
    (( ${+_tb_ba[$_tb_name]} )) && [[ $_tb_value == "${_tb_ba[$_tb_name]}" ]] && continue
    [[ -n $_tb_name && $_tb_name != *[[:space:]=]* ]] || continue
    builtin alias -- "$_tb_name=$_tb_value" 2>/dev/null
  done
  return 0
}

# Keeps a user's precmd or preexec function by moving it into the hook list.
_terminal_adopt_hooks() {
  emulate -L zsh
  local hook moved
  for hook in precmd preexec; do
    (( ${+functions[$hook]} )) || continue
    moved=_terminal_user_$hook
    (( ${+functions[$moved]} )) && moved=_terminal_rc_$hook
    functions[$moved]=${functions[$hook]}
    unfunction $hook
    if [[ $hook == precmd ]]; then
      precmd_functions+=($moved)
    else
      preexec_functions+=($moved)
    fi
  done
}

# Saves a user's line hook so it still runs beside Next's.
_terminal_save_widget() {
  emulate -L zsh
  local hook=$1
  if (( ! ${+widgets[$hook]} && ${+functions[$hook]} )); then zle -N $hook; fi
  [[ ${widgets[$hook]:-} == user:* ]] || return 0
  local fn=${widgets[$hook]#user:}
  if [[ $fn == "$hook" ]]; then
    functions[_terminal_user_$hook]=${functions[$fn]}
    zle -N _terminal_user_$hook
  elif [[ $fn != azhw:* ]]; then
    zle -A $hook _terminal_user_$hook
  else
    return 0
  fi
  zle -D $hook
}

# Installs Next's line hook after any hooks added with add-zle-hook-widget.
_terminal_add_widget() {
  emulate -L zsh
  local hook=$1
  if [[ ${widgets[$hook]:-} == "user:azhw:$hook" ]] && (( ${+functions[add-zle-hook-widget]} )); then
    functions[_terminal_$hook]=${functions[$hook]}
    zle -N _terminal_$hook
    add-zle-hook-widget $hook _terminal_$hook
  else
    zle -N $hook
  fi
}

# Next's prompt hook runs last, and its keys stay bound.
_terminal_claim() {
  emulate -L zsh
  local map
  _terminal_adopt_hooks
  precmd_functions=(${precmd_functions:#_terminal_precmd} _terminal_precmd)
  preexec_functions=(${preexec_functions:#_terminal_preexec} _terminal_preexec)
  bindkey '^G' _enable_click
  bindkey '^I' _accept_path
  _menu_bind
  for map in main emacs viins vicmd; do
    bindkey -M $map $'\e[<' _mouse
    bindkey -M $map $'\e[>' _item_click
  done
  (( ! ${+_tbg_on} )) || _tbg_attach
}

# Runs between the user's files and Next's setup.
_terminal_prepare() {
  _terminal_reset_options
  emulate -L zsh
  # Hide user aliases while Next's functions are parsed.
  (( $#aliases )) && _terminal_aliases=("${(@kv)aliases}")
  (( $#galiases )) && _terminal_galiases=("${(@kv)galiases}")
  (( $#saliases )) && _terminal_saliases=("${(@kv)saliases}")
  builtin unalias -m '*' 2>/dev/null
  builtin unalias -sm '*' 2>/dev/null
  _terminal_adopt_hooks
  _terminal_save_widget zle-line-init
  _terminal_save_widget zle-line-finish
  # Next draws its own prompt and inline suggestion.
  RPROMPT=''
  RPS2=''
  precmd_functions=(${precmd_functions:#(_p9k_precmd|prompt_starship_precmd)})
  preexec_functions=(${preexec_functions:#(_p9k_preexec|prompt_starship_preexec)})
  if (( ${+functions[_zsh_autosuggest_start]} )); then
    precmd_functions=(${precmd_functions:#_zsh_autosuggest_start})
    typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1
  fi
  return 0
}

# Called by .zshrc once Next's setup is in place.
_terminal_restore_aliases() {
  emulate -L zsh
  local name
  for name in "${(@k)_terminal_aliases}"; do
    case $name in ls|pwd|open|edit|cats|files|help|ssh) continue ;; esac
    (( ${+aliases[$name]} )) || aliases[$name]=${_terminal_aliases[$name]}
  done
  for name in "${(@k)_terminal_galiases}"; do galiases[$name]=${_terminal_galiases[$name]}; done
  for name in "${(@k)_terminal_saliases}"; do saliases[$name]=${_terminal_saliases[$name]}; done
  unset _terminal_aliases _terminal_galiases _terminal_saliases _terminal_fpath
  (( ! ${+_tbg_on} )) || _tbg_before_rc
}

if [[ -o interactive && ${TERMINAL_NORC:-} != 1 && -n ${HOME:-} ]]; then
  _terminal_load=1
  if [[ -n ${TERMINAL_ZDOTDIR:-} ]]; then export ZDOTDIR=$TERMINAL_ZDOTDIR; fi
  _terminal_setting NEXT_LOAD_SHELL_RC 1
  _terminal_mode=$REPLY
  _terminal_setting NEXT_LOAD_BASH_RC auto
  _terminal_bash=${(L)REPLY}
fi

if (( _terminal_load )) && _terminal_on "$_terminal_mode" && [[ ${${ZDOTDIR:-$HOME}:A} != "${_terminal_root:A}" && ${${ZDOTDIR:-$HOME}:A} != "${_terminal_root:A}/shell" ]]; then
  _terminal_loaded=1
  # /etc/zshrc pointed this into the shell/ folder.
  HISTFILE=${ZDOTDIR:-$HOME}/.zsh_history
  if [[ $_terminal_bash == auto ]]; then
    if [[ -r ${ZDOTDIR:-$HOME}/.zshrc ]]; then _terminal_bash=0; else _terminal_bash=1; fi
  fi
  _terminal_setting NEXT_LOAD_BACKGROUND 1
  builtin source "$_terminal_root/shell/background.zsh"
  if _terminal_on "$REPLY" && _tbg_setup; then
    # The files are sourced outside any function so `typeset` stays global.
    exec {_tbg_fd}< <(
      _tbg_worker_begin
      if _terminal_on "$_terminal_bash"; then _terminal_import_bash; fi
      for _terminal_file in .zshenv .zprofile .zshrc .zlogin; do
        if [[ -r ${ZDOTDIR:-$HOME}/$_terminal_file ]]; then
          { builtin source "${ZDOTDIR:-$HOME}/$_terminal_file" } always { TRY_BLOCK_ERROR=0 }
        fi
      done
      _tbg_worker_end
    )
    _tbg_start
  else
    # Bash values go first so anything in the Zsh files takes precedence.
    if _terminal_on "$_terminal_bash"; then _terminal_import_bash; fi
    for _terminal_file in .zshenv .zprofile .zshrc .zlogin; do
      if [[ -r ${ZDOTDIR:-$HOME}/$_terminal_file ]]; then
        { builtin source "${ZDOTDIR:-$HOME}/$_terminal_file" } always { TRY_BLOCK_ERROR=0 }
      fi
    done
  fi
  unset _terminal_file
  _terminal_reset_options
  _terminal_prepare
fi
builtin unset _terminal_mode _terminal_bash
builtin true
