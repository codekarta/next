# Loads personal startup files in a background shell so the prompt appears at once.
# The result of the previous launch is reused while those files are unchanged.
#
# Saved items are keyed "<kind>:<name>":
#   v variable            l search path         f function        u autoloaded function
#   a alias               g global alias        s suffix alias    d named directory
#   m module              b bashcompinit        c completion      e completion service
#   p pattern completion  q post-pattern completion

typeset -gA _tbg_base _tbg_new _tbg_was _tbg_set _tbg_kept _tbg_own
typeset -g _tbg_dir='' _tbg_cache='' _tbg_out='' _tbg_stamp='' _tbg_got='' _tbg_text=''
typeset -gi _tbg_fd=-1 _tbg_cold=0 _tbg_ok=0 _tbg_on=0

_tbg_skip() {
  case $1 in
    (HOME|PWD|OLDPWD|SHLVL|SHELL|TERM|TERM_*|TTY|TTYIDLE|COLUMNS|LINES|IFS|OPTARG|OPTIND) ;;
    (HISTFILE|HISTSIZE|HISTCHARS|histchars|SAVEHIST|HISTORY_IGNORE|HISTCMD|PS[0-9]|PROMPT*|prompt|RPROMPT*|RPS[0-9]|SPROMPT) ;;
    (ZSH_*|zsh_*|zle_*|ZLE_*|KEYTIMEOUT|BAUD|LISTMAX|LOGCHECK|WATCHFMT|WATCH|watch|TIMEFMT|REPORTTIME) ;;
    (MAILCHECK|NULLCMD|READNULLCMD|POSTEDIT|TMPPREFIX|KEYBOARD_HACK|WORDCHARS|FUNCNEST|TRY_BLOCK_*) ;;
    (REPLY|reply|match|mbegin|mend|MATCH|MBEGIN|MEND|BUFFER|LBUFFER|RBUFFER|CURSOR|POSTDISPLAY|PREDISPLAY) ;;
    (region_highlight|WIDGET|LASTWIDGET|KEYS|KEYS_QUEUED_COUNT|NUMERIC|CUTBUFFER|killring|MARK|PENDING|UNDO_*|YANK_*|LASTABORTEDSEARCH|LASTSEARCH|registers|ISEARCHMATCH_*) ;;
    (*_functions|dirstack|psvar|PSVAR|fignore|FIGNORE|module_path|MODULE_PATH) ;;
    (path|PATH|fpath|FPATH|manpath|MANPATH|cdpath|CDPATH|mailpath|MAILPATH) ;;
    (_comp*|_patcomps|_postpatcomps|_services|_lastcomp|compprefuncs|comppostfuncs|compstate|compcontext|compcurrent|words|CURRENT|PREFIX|SUFFIX|IPREFIX|ISUFFIX|QIPREFIX|QISUFFIX|redirections) ;;
    (TERMINAL_*|BTERM_*|NEXT_LOAD_*|CLICOLOR|GPG_TTY|SSH_TTY|WINDOWID|ITERM_SESSION_ID|TMUX_PANE) ;;
    (_terminal_*|_tbg_*|_tb_*|_items|_serial|_prompt_width|_crumbs|_rows|_listing_dir|_open_files_dir) ;;
    (_matches|_candidate|_suggest_*|_menu_*|_fit_*|_p9k*|_zsh_autosuggest*|STARSHIP_SESSION_KEY|root|short|tool) ;;
    *) [[ $1 != [A-Za-z_][A-Za-z0-9_]# ]] ;;
  esac
}

_tbg_skip_fn() {
  case $1 in
    (_terminal_*|_tbg_*|precmd|preexec|chpwd|periodic|zshexit|zshaddhistory|zsh_directory_name|TRAP*) ;;
    (zle-*|azhw:*|compinit|compdef|compdump|compaudit|compinstall|compstyle|bashcompinit|complete|compgen|_bash_complete) ;;
    (_p9k*|_zsh_autosuggest*|_zsh_highlight*|prompt_starship_*) ;;
    (ls|pwd|open|edit|cats|files|help|ssh|_register_item|_folder_name|_encode_path|_report_tab|_location) ;;
    (_long_listing|_print_item|_pwd_line|_fit_columns|_shorten_label|_short_listing|_visit|_item_click) ;;
    (_mouse|_enable_click|_disable_click|_open_files_once|_suggest|_accept_path|_menu_*|_rank_names|_collect_matches|_find_matches|_in_zle|_insert_candidate|_bound_widget) ;;
    (*) return 1 ;;
  esac
}

# Encodes the current value of variable $1 into REPLY. Fails if it cannot be carried.
_tbg_enc() {
  local _tbg_n=$1 _tbg_t=${parameters[$1]:-} _tbg_x=''
  local -a _tbg_l
  REPLY=''
  [[ -n $_tbg_t ]] || return 0
  case $_tbg_t in
    (*special*|*local*|*tied*|*hideval*) return 1 ;;
    (*export*) _tbg_x=x ;;
  esac
  case $_tbg_t in
    (scalar*) REPLY="s$_tbg_x|${(P)_tbg_n}" ;;
    (integer*) REPLY="i$_tbg_x|${(P)_tbg_n}" ;;
    (float*) REPLY="f$_tbg_x|${(P)_tbg_n}" ;;
    (array*)
      _tbg_l=( "${(@P)_tbg_n}" )
      REPLY="a|${(j: :)${(@qqqq)_tbg_l}}" ;;
    (association*)
      _tbg_l=( "${(@kvP)_tbg_n}" )
      REPLY="h|${(j: :)${(@qqqq)_tbg_l}}" ;;
    (*) return 1 ;;
  esac
  return 0
}

# Gives variable $1 the encoded value $2. An empty value unsets it.
_tbg_put() {
  local _tbg_n=$1 _tbg_v=$2 _tbg_t=${parameters[$1]:-} _tbg_k _tbg_d
  local -a _tbg_l
  [[ $_tbg_t != *readonly* ]] || return 0
  if [[ -z $_tbg_v || $_tbg_v == '-' ]]; then
    [[ -z $_tbg_t ]] || builtin unset -- $_tbg_n
    return 0
  fi
  _tbg_k=${_tbg_v%%|*} _tbg_d=${_tbg_v#*|}
  case $_tbg_k[1] in
    (s) [[ -z $_tbg_t || $_tbg_t == scalar* ]] || builtin unset -- $_tbg_n
        : ${(P)_tbg_n::=$_tbg_d} ;;
    (i) [[ -z $_tbg_t || $_tbg_t == integer* ]] || builtin unset -- $_tbg_n
        builtin typeset -gi "$_tbg_n=$_tbg_d" ;;
    (f) [[ -z $_tbg_t || $_tbg_t == float* ]] || builtin unset -- $_tbg_n
        builtin typeset -gF "$_tbg_n=$_tbg_d" ;;
    (a) [[ -z $_tbg_t || $_tbg_t == array* ]] || builtin unset -- $_tbg_n
        builtin eval "_tbg_l=( $_tbg_d )"
        builtin set -A $_tbg_n "${(@)_tbg_l}" ;;
    (h) [[ $_tbg_t == association* ]] || { [[ -z $_tbg_t ]] || builtin unset -- $_tbg_n; builtin typeset -gA $_tbg_n }
        builtin eval "_tbg_l=( $_tbg_d )"
        builtin set -A $_tbg_n "${(@)_tbg_l}" ;;
  esac
  if [[ $_tbg_k == ?x ]]; then
    builtin export $_tbg_n
  elif [[ $_tbg_t == *export* ]]; then
    builtin typeset -g +x $_tbg_n
  fi
  return 0
}

_tbg_join() { REPLY=${(j: :)${(@qqqq)@}}; }

# Replays the change from list $1 to list $2 onto the list in the remaining
# arguments. Sets reply.
_tbg_merge() {
  local -a _tbg_a _tbg_b _tbg_c _tbg_pre _tbg_post
  local _tbg_e
  local -i _tbg_seen=0
  builtin eval "_tbg_a=( $1 ); _tbg_b=( $2 )"
  shift 2
  _tbg_c=( "$@" )
  if [[ "${(j.:.)_tbg_a}" == "${(j.:.)_tbg_c}" ]]; then
    reply=( "${(@)_tbg_b}" )
    return 0
  fi
  for _tbg_e in "${(@)_tbg_b}"; do
    if (( ${_tbg_a[(Ie)$_tbg_e]} )); then
      _tbg_seen=1
    elif (( ! ${_tbg_c[(Ie)$_tbg_e]} )); then
      if (( _tbg_seen )); then _tbg_post+=("$_tbg_e"); else _tbg_pre+=("$_tbg_e"); fi
    fi
  done
  local -a _tbg_gone=( "${(@)_tbg_a:|_tbg_b}" )
  _tbg_c=( "${(@)_tbg_c:|_tbg_gone}" )
  reply=( "${(@)_tbg_pre}" "${(@)_tbg_c}" "${(@)_tbg_post}" )
}

# Records the state this shell had before any startup file ran.
_tbg_snapshot() {
  emulate -L zsh
  setopt extendedglob
  local _tbg_n _tbg_t
  for _tbg_n _tbg_t in "${(@kv)parameters}"; do
    [[ $_tbg_t != (*special*|*local*|*readonly*) ]] || continue
    _tbg_skip "$_tbg_n" && continue
    _tbg_enc "$_tbg_n" && _tbg_base[v:$_tbg_n]=$REPLY
  done
  for _tbg_n in path fpath manpath cdpath mailpath; do
    _tbg_join "${(@P)_tbg_n}"
    _tbg_base[l:$_tbg_n]=$REPLY
  done
  for _tbg_n _tbg_t in "${(@kv)functions}"; do _tbg_base[f:$_tbg_n]=$_tbg_t; done
  for _tbg_n _tbg_t in "${(@kv)aliases}"; do _tbg_base[a:$_tbg_n]=$_tbg_t; done
  for _tbg_n _tbg_t in "${(@kv)galiases}"; do _tbg_base[g:$_tbg_n]=$_tbg_t; done
  for _tbg_n _tbg_t in "${(@kv)saliases}"; do _tbg_base[s:$_tbg_n]=$_tbg_t; done
  for _tbg_n _tbg_t in "${(@kv)nameddirs}"; do _tbg_base[d:$_tbg_n]=$_tbg_t; done
  for _tbg_n in ${(k)modules[(R)loaded]}; do _tbg_base[m:$_tbg_n]=1; done
}

# Prepares background loading. Fails when the files should load in this shell.
_tbg_setup() {
  emulate -L zsh
  setopt extendedglob
  [[ -t 0 && -t 1 && -z ${ZSH_EXECUTION_STRING:-} ]] || return 1
  zmodload zsh/mapfile zsh/system 2>/dev/null || return 1
  zmodload -F zsh/files b:zf_mkdir b:zf_mv b:zf_rm b:zf_chmod 2>/dev/null || return 1
  local _tbg_zdot=${ZDOTDIR:-$HOME} _tbg_f _tbg_id
  local -a _tbg_watched=( $_tbg_zdot/.zshenv $_tbg_zdot/.zprofile $_tbg_zdot/.zshrc $_tbg_zdot/.zlogin ) _tbg_loose
  local -i _tbg_bash=0 _tbg_found=0
  if _terminal_on "$_terminal_bash"; then
    _tbg_bash=1
    _tbg_watched+=( $HOME/.bash_profile $HOME/.bash_login $HOME/.profile $HOME/.bashrc )
  fi
  _tbg_stamp="1|$ZSH_VERSION|$HOME|$_tbg_zdot|$_tbg_bash|$_terminal_root"
  for _tbg_f in "${_tbg_watched[@]}"; do
    [[ -f $_tbg_f && -r $_tbg_f ]] || continue
    _tbg_found=1
    _tbg_stamp+=$'\n'"== $_tbg_f"$'\n'"${mapfile[$_tbg_f]}"
  done
  (( _tbg_found )) || return 1

  # Saved variables can hold secrets, so only this user may read them.
  _tbg_dir=${XDG_CACHE_HOME:-$HOME/.cache}/next-shell
  [[ -d $_tbg_dir ]] || ( builtin umask 077; zf_mkdir -p -m 700 -- "$_tbg_dir" ) 2>/dev/null || return 1
  [[ -O $_tbg_dir && ! -L $_tbg_dir && -w $_tbg_dir ]] || return 1
  _tbg_loose=( $_tbg_dir(N^f:go-rwx:) )
  if (( $#_tbg_loose )); then zf_chmod 700 -- "$_tbg_dir" 2>/dev/null || return 1; fi
  _tbg_id=${_tbg_zdot//[^A-Za-z0-9]/_}
  _tbg_cache=$_tbg_dir/startup-${_tbg_id[-80,-1]}-$_tbg_bash.zsh
  _tbg_out=$_tbg_dir/pending-$$-$RANDOM
  _tbg_snapshot
  return 0
}

# --- Background shell ---

_tbg_worker_begin() {
  builtin exec {_tbg_pipe}>&1
  builtin exec </dev/null >/dev/null 2>&1
  # Remember the default completions so only the user's additions are saved.
  typeset -gA _tbg_def
  local _tbg_dump
  _tbg_dump=$(
    builtin autoload -Uz compinit
    compinit -C -i -d "${TERMINAL_CACHE:-$_terminal_root/.blood}/zcompdump"
    _tbg_comp_items
    builtin typeset -p _tbg_items
  )
  builtin eval "${_tbg_dump/typeset -A/typeset -gA}"
  _tbg_def=( "${(@kv)_tbg_items}" )
  builtin unset _tbg_items
}

_tbg_comp_items() {
  typeset -gA _tbg_items=()
  local _tbg_n _tbg_v
  for _tbg_n _tbg_v in "${(@kv)_comps}"; do _tbg_items[c:$_tbg_n]=$_tbg_v; done
  for _tbg_n _tbg_v in "${(@kv)_services}"; do _tbg_items[e:$_tbg_n]=$_tbg_v; done
  for _tbg_n _tbg_v in "${(@kv)_patcomps}"; do _tbg_items[p:$_tbg_n]=$_tbg_v; done
  for _tbg_n _tbg_v in "${(@kv)_postpatcomps}"; do _tbg_items[q:$_tbg_n]=$_tbg_v; done
  for _tbg_n in ${(k)functions}; do _tbg_items[f:$_tbg_n]=1; done
}

_tbg_worker_end() {
  _terminal_reset_options
  builtin trap - EXIT
  emulate -L zsh
  setopt extendedglob noaliases
  builtin umask 077
  local _tbg_n _tbg_t _tbg_v _tbg_k _tbg_kind _tbg_tab
  local -a _tbg_lines _tbg_l
  local -A _tbg_now

  for _tbg_n _tbg_t in "${(@kv)parameters}"; do
    [[ $_tbg_t != (*special*|*local*) ]] || continue
    _tbg_skip "$_tbg_n" && continue
    _tbg_enc "$_tbg_n" || continue
    _tbg_now[v:$_tbg_n]=1
    [[ ${_tbg_base[v:$_tbg_n]-} == "$REPLY" ]] && continue
    _tbg_new[v:$_tbg_n]=$REPLY
    _tbg_was[v:$_tbg_n]=${_tbg_base[v:$_tbg_n]-}
  done
  for _tbg_k in ${(k)_tbg_base[(I)v:*]}; do
    (( ${+_tbg_now[$_tbg_k]} || ${+parameters[${_tbg_k#v:}]} )) && continue
    _tbg_new[$_tbg_k]='-'
    _tbg_was[$_tbg_k]=${_tbg_base[$_tbg_k]}
  done
  for _tbg_n in path fpath manpath cdpath mailpath; do
    _tbg_join "${(@P)_tbg_n}"
    [[ $REPLY == "${_tbg_base[l:$_tbg_n]}" ]] && continue
    _tbg_new[l:$_tbg_n]=$REPLY
    _tbg_was[l:$_tbg_n]=${_tbg_base[l:$_tbg_n]}
  done

  # Folders added to fpath bring completions even when the user ran no compinit.
  if (( ! ${+_comps} && ${+_tbg_new[l:fpath]} )); then
    builtin autoload -Uz compinit
    compinit -i -d "$_tbg_dir/zcompdump"
  fi
  if (( ${+functions[_bash_complete]} )) && [[ ${functions[_bash_complete]} != 'builtin autoload'* ]]; then
    _tbg_new[b:bashcompinit]=1
  fi
  if (( ${+_comps} )); then
    _tbg_comp_items
    for _tbg_k _tbg_v in "${(@kv)_tbg_items}"; do
      [[ $_tbg_k == f:* || ${_tbg_def[$_tbg_k]-} == "$_tbg_v" ]] || _tbg_new[$_tbg_k]=$_tbg_v
    done
  fi

  for _tbg_n _tbg_v in "${(@kv)functions}"; do
    # Default completions and helpers belong to each shell.
    (( ${+_tbg_def[f:$_tbg_n]} )) && continue
    _tbg_skip_fn "$_tbg_n" && continue
    if [[ $_tbg_v == 'builtin autoload -X'* ]]; then
      _tbg_t=''
      (( ! ${+functions_source} )) || _tbg_t=${functions_source[$_tbg_n]-}
      _tbg_new[u:$_tbg_n]=$_tbg_t
    else
      _tbg_new[f:$_tbg_n]=$_tbg_v
    fi
  done
  for _tbg_kind _tbg_tab in a aliases g galiases s saliases d nameddirs; do
    for _tbg_n _tbg_v in "${(@kvP)_tbg_tab}"; do
      [[ -n $_tbg_n ]] || continue
      _tbg_k=$_tbg_kind:$_tbg_n
      (( ${+_tbg_base[$_tbg_k]} )) && [[ ${_tbg_base[$_tbg_k]} == "$_tbg_v" ]] && continue
      _tbg_new[$_tbg_k]=$_tbg_v
    done
  done
  for _tbg_n in ${(k)modules[(R)loaded]}; do
    (( ${+_tbg_base[m:$_tbg_n]} )) && continue
    [[ $_tbg_n == zsh/(complist|computil|complete|zle|zleparameter|terminfo|termcap|zutil|parameter|zpty|files) ]] && continue
    _tbg_new[m:$_tbg_n]=1
  done

  _tbg_lines=( "_tbg_got=${(qqqq)_tbg_stamp}" "_tbg_new=(" )
  for _tbg_k in ${(ko)_tbg_new}; do _tbg_lines+=( "${(qqqq)_tbg_k} ${(qqqq)_tbg_new[$_tbg_k]}" ); done
  _tbg_lines+=( ")" "_tbg_was=(" )
  for _tbg_k in ${(ko)_tbg_was}; do _tbg_lines+=( "${(qqqq)_tbg_k} ${(qqqq)_tbg_was[$_tbg_k]}" ); done
  _tbg_lines+=( ")" "_tbg_ok=1" )
  _tbg_v=${(F)_tbg_lines}$'\n'
  mapfile[$_tbg_out]=$_tbg_v
  if [[ ! -f $_tbg_cache || ${mapfile[$_tbg_cache]} != "$_tbg_v" ]]; then
    mapfile[$_tbg_out.cache]=$_tbg_v
    zf_mv -f -- "$_tbg_out.cache" "$_tbg_cache"
  fi
  # Results that no shell collected.
  _tbg_l=( $_tbg_dir/pending-*(N.mh+1) )
  (( ! $#_tbg_l )) || zf_rm -f -- "${_tbg_l[@]}"
  builtin print -u $_tbg_pipe r
  builtin exit 0
}

# --- This shell ---

# Reads saved items from file $1. Fails unless they match the current startup files.
_tbg_read() {
  _tbg_new=() _tbg_was=() _tbg_got='' _tbg_ok=0
  [[ -f $1 && -O $1 && ! -L $1 ]] || return 1
  REPLY=${mapfile[$1]}
  [[ $REPLY == *$'\n_tbg_ok=1\n' ]] || return 1
  { builtin eval "$REPLY" } always { TRY_BLOCK_ERROR=0 }
  (( _tbg_ok )) && [[ $_tbg_got == "$_tbg_stamp" ]]
}

# The value variable item $1 should get here, given what this shell started with.
_tbg_var_target() {
  local _tbg_k=$1 _tbg_v=${_tbg_new[$1]} _tbg_w=${_tbg_was[$1]-} _tbg_b=${_tbg_base[$1]-}
  local -a reply
  if [[ $_tbg_v == '-' ]]; then _tbg_v=''; fi
  if [[ $_tbg_w == "$_tbg_b" ]]; then
    REPLY=$_tbg_v
    return 0
  fi
  # This launch started with a different value. Merge search-path style lists
  # and leave anything else for the fresh result.
  [[ $_tbg_k == *PATH* && $_tbg_v == s*'|'* && ( -z $_tbg_w || $_tbg_w == s*'|'* ) && ( -z $_tbg_b || $_tbg_b == s*'|'* ) ]] || return 1
  local _tbg_x _tbg_y
  if [[ -n $_tbg_w ]]; then _tbg_join ${(s.:.)${_tbg_w#*|}}; else REPLY=''; fi
  _tbg_x=$REPLY
  _tbg_join ${(s.:.)${_tbg_v#*|}}
  _tbg_y=$REPLY
  if [[ -n $_tbg_b ]]; then _tbg_merge "$_tbg_x" "$_tbg_y" ${(s.:.)${_tbg_b#*|}}; else _tbg_merge "$_tbg_x" "$_tbg_y"; fi
  REPLY="${_tbg_v%%|*}|${(j.:.)reply}"
}

# Current state of item $1 in REPLY. Fails when the item is absent.
_tbg_cur() {
  local _tbg_n=${1#?:}
  REPLY=''
  case ${1[1]} in
    (v) _tbg_enc "$_tbg_n" || { REPLY=$'\0locked'; return 0 }; [[ -n $REPLY ]] ;;
    (f) (( ${+functions[$_tbg_n]} )) || return 1
        REPLY=${functions[$_tbg_n]}
        [[ $REPLY != 'builtin autoload -X'* ]] ;;
    (u) (( ${+functions[$_tbg_n]} )) ;;
    (a) (( ${+aliases[$_tbg_n]} )) && REPLY=${aliases[$_tbg_n]} ;;
    (g) (( ${+galiases[$_tbg_n]} )) && REPLY=${galiases[$_tbg_n]} ;;
    (s) (( ${+saliases[$_tbg_n]} )) && REPLY=${saliases[$_tbg_n]} ;;
    (d) (( ${+nameddirs[$_tbg_n]} )) && REPLY=${nameddirs[$_tbg_n]} ;;
    (c) (( ${+_comps[$_tbg_n]} )) && REPLY=${_comps[$_tbg_n]} ;;
    (e) (( ${+_services[$_tbg_n]} )) && REPLY=${_services[$_tbg_n]} ;;
    (p) (( ${+_patcomps[$_tbg_n]} )) && REPLY=${_patcomps[$_tbg_n]} ;;
    (q) (( ${+_postpatcomps[$_tbg_n]} )) && REPLY=${_postpatcomps[$_tbg_n]} ;;
    (*) return 1 ;;
  esac
}

_tbg_install() {
  local _tbg_n=${1#?:} _tbg_v=$2
  case ${1[1]} in
    (v) _tbg_put "$_tbg_n" "$_tbg_v" ;;
    (f) functions[$_tbg_n]=$_tbg_v ;;
    (u) if [[ -n $_tbg_v && -f $_tbg_v ]]; then builtin autoload -Uz -- "$_tbg_v"; else builtin autoload -Uz -- "$_tbg_n"; fi ;;
    (a) aliases[$_tbg_n]=$_tbg_v ;;
    (g) galiases[$_tbg_n]=$_tbg_v ;;
    (s) saliases[$_tbg_n]=$_tbg_v ;;
    (d) nameddirs[$_tbg_n]=$_tbg_v ;;
    (c) _comps[$_tbg_n]=$_tbg_v ;;
    (e) _services[$_tbg_n]=$_tbg_v ;;
    (p) _patcomps[$_tbg_n]=$_tbg_v ;;
    (q) _postpatcomps[$_tbg_n]=$_tbg_v ;;
    (m) zmodload -- "$_tbg_n" ;;
    (b) builtin autoload -Uz bashcompinit && bashcompinit ;;
  esac
  return 0
}

_tbg_remove() {
  local _tbg_n=${1#?:}
  if (( ${+_tbg_kept[$1]} )); then
    _tbg_install "$1" "${_tbg_kept[$1]}"
    return 0
  fi
  case ${1[1]} in
    (v) _tbg_put "$_tbg_n" '' ;;
    (f|u) builtin unfunction -- "$_tbg_n" ;;
    (a) builtin unset "aliases[$_tbg_n]" ;;
    (g) builtin unset "galiases[$_tbg_n]" ;;
    (s) builtin unset "saliases[$_tbg_n]" ;;
    (d) builtin unset "nameddirs[$_tbg_n]" ;;
    (c) builtin unset "_comps[$_tbg_n]" ;;
    (e) builtin unset "_services[$_tbg_n]" ;;
    (p) builtin unset "_patcomps[$_tbg_n]" ;;
    (q) builtin unset "_postpatcomps[$_tbg_n]" ;;
  esac
  return 0
}

# Brings search path $1 up to date with the saved change.
_tbg_list() {
  local _tbg_k=l:$1 _tbg_n=$1 _tbg_head='' _tbg_prev _tbg_next
  local -a reply _tbg_c
  _tbg_prev=${_tbg_set[$_tbg_k]-${_tbg_base[$_tbg_k]}}
  if (( ${+_tbg_new[$_tbg_k]} )); then
    builtin eval "_tbg_c=( ${_tbg_base[$_tbg_k]} )"
    _tbg_merge "${_tbg_was[$_tbg_k]}" "${_tbg_new[$_tbg_k]}" "${(@)_tbg_c}"
    _tbg_join "${(@)reply}"
    _tbg_next=$REPLY
  else
    _tbg_next=${_tbg_base[$_tbg_k]}
  fi
  [[ $_tbg_next != "$_tbg_prev" ]] || return 0
  _tbg_c=( "${(@P)_tbg_n}" )
  # Next's own tools stay first.
  if [[ $_tbg_n == path && ${_tbg_c[1]-} == "$_terminal_root/.blood/bin" ]]; then
    _tbg_head=${_tbg_c[1]}
    shift _tbg_c
  fi
  _tbg_merge "$_tbg_prev" "$_tbg_next" "${(@)_tbg_c}"
  [[ -z $_tbg_head ]] || reply=( "$_tbg_head" "${(@)reply:#$_tbg_head}" )
  builtin set -A $_tbg_n "${(@)reply}"
  _tbg_set[$_tbg_k]=$_tbg_next
}

# Applies the items in _tbg_new. Phase `early` runs before Next's setup,
# `comps` right after it, and `late` once the shell is in use.
_tbg_apply() {
  emulate -L zsh
  setopt extendedglob noaliases
  local _tbg_phase=$1 _tbg_k _tbg_v _tbg_n
  local -i _tbg_have
  local -a reply

  for _tbg_n in path fpath manpath cdpath mailpath; do
    # fpath waits until Next has loaded its own completions.
    if [[ $_tbg_phase == late || ( $_tbg_phase == early && $_tbg_n != fpath ) || ( $_tbg_phase == comps && $_tbg_n == fpath ) ]]; then
      _tbg_list $_tbg_n
    fi
  done
  if [[ $_tbg_phase != early ]] && (( ${+_tbg_new[b:bashcompinit]} && ! ${+_tbg_set[b:bashcompinit]} )); then
    _tbg_install b:bashcompinit 1
    _tbg_set[b:bashcompinit]=1
  fi

  # Drop what the previous result had and this one no longer has.
  if [[ $_tbg_phase == late ]]; then
    for _tbg_k in ${(k)_tbg_set}; do
      [[ $_tbg_k != [lmb]:* ]] || continue
      (( ! ${+_tbg_new[$_tbg_k]} )) || continue
      _tbg_cur "$_tbg_k" || REPLY=''
      [[ $REPLY != "${_tbg_set[$_tbg_k]}" ]] || _tbg_remove "$_tbg_k"
      builtin unset "_tbg_set[$_tbg_k]" "_tbg_kept[$_tbg_k]"
    done
  fi

  for _tbg_k _tbg_v in "${(@kv)_tbg_new}"; do
    case $_tbg_k[1] in
      (l|b) continue ;;
      (c|e|p|q) [[ $_tbg_phase != early ]] || continue ;;
      (*) [[ $_tbg_phase != comps ]] || continue ;;
    esac
    _tbg_n=${_tbg_k#?:}
    case $_tbg_k[1] in
      (v) _tbg_skip "$_tbg_n" && continue
          _tbg_var_target "$_tbg_k" || continue
          _tbg_v=$REPLY ;;
      (f|u) _tbg_skip_fn "$_tbg_n" && continue ;;
      (a) [[ $_tbg_n != (ls|pwd|open|edit|cats|files|help|ssh) ]] || continue ;;
      (m) (( ${+_tbg_set[$_tbg_k]} )) && continue
          _tbg_install "$_tbg_k" 1
          _tbg_set[$_tbg_k]=1
          continue ;;
    esac
    _tbg_have=0
    _tbg_cur "$_tbg_k" && _tbg_have=1
    (( _tbg_have )) || REPLY=''
    if (( ${+_tbg_set[$_tbg_k]} )); then
      # Leave alone anything changed since it was applied.
      [[ $_tbg_k != u:* && $REPLY == "${_tbg_set[$_tbg_k]}" && $_tbg_v != "$REPLY" ]] || continue
    elif [[ $_tbg_phase == late ]]; then
      (( ! ${+_tbg_own[$_tbg_k]} )) || continue
      case $_tbg_k[1] in
        (v|a|g|s|d)
          [[ $REPLY == "${_tbg_base[$_tbg_k]-}" ]] || continue
          (( _tbg_have == ${+_tbg_base[$_tbg_k]} )) || continue ;;
        (f|u) (( ! _tbg_have )) || continue ;;
      esac
      (( ! _tbg_have )) || _tbg_kept[$_tbg_k]=$REPLY
    else
      (( ! _tbg_have )) || _tbg_kept[$_tbg_k]=$REPLY
    fi
    _tbg_install "$_tbg_k" "$_tbg_v"
    if [[ $_tbg_k == [fu]:* ]]; then
      _tbg_set[$_tbg_k]=${functions[$_tbg_n]-}
      [[ $_tbg_k == f:* ]] || _tbg_set[$_tbg_k]=''
    else
      _tbg_cur "$_tbg_k" || REPLY=''
      _tbg_set[$_tbg_k]=$REPLY
    fi
  done
  return 0
}

# Uses the previous launch's result when it is still valid.
_tbg_start() {
  emulate -L zsh
  setopt extendedglob
  _tbg_on=1
  if _tbg_read "$_tbg_cache" 2>/dev/null; then
    _tbg_text=${mapfile[$_tbg_cache]}
    _tbg_apply early 2>/dev/null
  else
    _tbg_cold=1
    _tbg_new=() _tbg_was=()
  fi
  return 0
}

# Called after Next's setup and before ~/.nextrc.
_tbg_before_rc() {
  (( _tbg_on )) || return 0
  emulate -L zsh
  setopt extendedglob
  (( _tbg_cold )) || _tbg_apply comps 2>/dev/null
  if [[ -r $_terminal_rc ]]; then
    typeset -gA _tbg_rc_c=( "${(@kv)_comps}" ) _tbg_rc_a=( "${(@kv)aliases}" )
    typeset -gA _tbg_rc_f
    local _tbg_n _tbg_v
    for _tbg_n _tbg_v in "${(@kv)functions}"; do
      [[ $_tbg_v == 'builtin autoload -X'* ]] || _tbg_rc_f[$_tbg_n]=$_tbg_v
    done
  fi
  return 0
}

# Called once startup is complete.
_tbg_attach() {
  (( _tbg_on )) || return 0
  emulate -L zsh
  setopt extendedglob
  local _tbg_n _tbg_v _tbg_k
  # Whatever ~/.nextrc removed or changed stays the way it left it.
  if (( ${+_tbg_rc_c} )); then
    for _tbg_n _tbg_v in "${(@kv)_comps}"; do
      [[ ${_tbg_rc_c[$_tbg_n]-} == "$_tbg_v" ]] || _tbg_own[c:$_tbg_n]=1
    done
    for _tbg_n in ${(k)_tbg_rc_a}; do (( ${+aliases[$_tbg_n]} )) || _tbg_own[a:$_tbg_n]=1; done
    for _tbg_n in ${(k)_tbg_rc_f}; do (( ${+functions[$_tbg_n]} )) || _tbg_own[f:$_tbg_n]=1; done
    builtin unset _tbg_rc_c _tbg_rc_a _tbg_rc_f
  fi
  # Next's own functions and aliases win over saved ones.
  for _tbg_k _tbg_v in "${(@kv)_tbg_set}"; do
    [[ $_tbg_k == [vaf]:* ]] || continue
    _tbg_cur "$_tbg_k" || REPLY=''
    [[ $REPLY == "$_tbg_v" ]] || { builtin unset "_tbg_set[$_tbg_k]"; _tbg_own[$_tbg_k]=1 }
  done

  zle -N _tbg_ready
  zle -F -w $_tbg_fd _tbg_ready
  precmd_functions=( _tbg_poll "${(@)precmd_functions}" )
  if (( _tbg_cold )); then
    preexec_functions=( _tbg_wait "${(@)preexec_functions}" )
    zle -A _accept_path _tbg_saved_accept
    zle -N _accept_path _tbg_accept
  fi
  return 0
}

_tbg_finish() {
  emulate -L zsh
  setopt extendedglob
  (( _tbg_fd >= 0 )) || return 0
  zle -F $_tbg_fd 2>/dev/null
  builtin exec {_tbg_fd}<&-
  _tbg_fd=-1
  precmd_functions=( "${(@)precmd_functions:#_tbg_poll}" )
  preexec_functions=( "${(@)preexec_functions:#_tbg_wait}" )
  if (( ${+widgets[_tbg_saved_accept]} )); then
    [[ ${widgets[_accept_path]-} != user:_tbg_accept ]] || zle -A _tbg_saved_accept _accept_path
    zle -D _tbg_saved_accept
  fi
  _tbg_cold=0
  if [[ ${1:-} == r && -f $_tbg_out ]]; then
    if [[ -z $_tbg_text || ${mapfile[$_tbg_out]} != "$_tbg_text" ]]; then
      if _tbg_read "$_tbg_out" 2>/dev/null; then
        _tbg_apply late 2>/dev/null
      fi
    fi
  fi
  [[ ! -e $_tbg_out ]] || zf_rm -f -- "$_tbg_out" 2>/dev/null
  builtin unset _tbg_base _tbg_new _tbg_was _tbg_set _tbg_kept _tbg_own _tbg_text _tbg_stamp _tbg_got
  return 0
}

_tbg_ready() {
  local _tbg_msg=''
  builtin read -r -u $_tbg_fd _tbg_msg
  _tbg_finish "$_tbg_msg"
}

_tbg_poll() {
  local _tbg_msg=''
  (( _tbg_fd >= 0 )) || return 0
  if sysread -t 0 -i $_tbg_fd -s 1 _tbg_msg 2>/dev/null; then
    _tbg_finish "$_tbg_msg"
  elif (( $? == 5 )); then
    _tbg_finish ''
  fi
  return 0
}

# Holds the first command until the startup files have loaded.
# Ctrl-C cancels that command; loading carries on in the background.
_tbg_wait() {
  (( _tbg_cold && _tbg_fd >= 0 )) || return 0
  local _tbg_msg='' _tbg_r=0
  _tbg_cold=0
  sysread -t 0.3 -i $_tbg_fd -s 1 _tbg_msg 2>/dev/null || _tbg_r=$?
  if (( _tbg_r == 4 )); then
    builtin print -nu2 -- $'\e[90mLoading startup files (Ctrl-C to cancel)...\e[0m'
    {
      builtin read -r -u $_tbg_fd _tbg_msg
    } always {
      builtin print -nu2 -- $'\r\e[K'
    }
  fi
  _tbg_finish "$_tbg_msg"
}

_tbg_accept() {
  if (( _tbg_cold && _tbg_fd >= 0 )); then
    zle -I
    _tbg_wait
  fi
  _accept_path "$@"
}
