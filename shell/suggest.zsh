# Inline path suggestions and the list of other matches opened with Down.

typeset -ga _matches _menu_marks
typeset -gi _menu_kept=0 _menu_tags=0
autoload -Uz is-at-least
is-at-least 5.9 && _menu_tags=1
typeset -g _candidate='' _suggest_key='' _suggest_word='' _menu_saved_esc=''
typeset -gi _suggest_active=0 _suggest_hist=0 _menu_open=0 _menu_index=1 _menu_top=1 _menu_cut=0
typeset -gA _menu_fallback

# Orders names so those starting with $1 in the same case come first. Sets reply.
_rank_names() {
  emulate -L zsh
  local typed=$1
  shift
  local -a sorted=( "${(@oi)@}" )
  reply=( "${(@M)sorted:#"$typed"*}" "${(@)sorted:#"$typed"*}" )
}

# Appends the ranked paths of kind $2 that match word $1 to _matches.
_collect_matches() {
  emulate -L zsh
  setopt extendedglob
  local word=$1 qual=$2 dir=''
  local -a hits reply
  case $qual in
    dirs) hits=( (#i)"$word"*(-/N) ) ;;
    files) hits=( (#i)"$word"*(-.N) ) ;;
    *) hits=( (#i)"$word"*(N) ) ;;
  esac
  (( $#hits )) || return 0
  if (( _menu_cut )); then
    dir=${hits[1][1,_menu_cut]}
    _rank_names "${word[_menu_cut+1,-1]}" "${(@)hits:t}"
    _matches+=( "$dir"${^reply[@]} )
  else
    _rank_names "$word" "${hits[@]}"
    _matches+=( "${reply[@]}" )
  fi
}

_find_matches() {
  emulate -L zsh
  _matches=()
  _suggest_word=''
  [[ -n $LBUFFER && -z $RBUFFER && $LBUFFER != *[[:space:]] ]] || return 0
  local word=${LBUFFER##*[[:space:]]}
  [[ $word != *[\'\"\\]* ]] || return 0
  local cmd=${${LBUFFER%%[[:space:]]*}:t:l}
  [[ $cmd == help && $LBUFFER != "$word" ]] && return 0
  # Keep filesystem paths expanded for globbing, ranking and directory checks.
  if [[ $word == '~' && -d $HOME ]]; then
    _suggest_word=$HOME
    _matches=( "$_suggest_word" )
    _menu_cut=0
    return 0
  elif [[ $word == '~/'* ]]; then
    [[ -n $HOME ]] || return 0
    word=${HOME%/}${word[2,-1]}
  fi
  _suggest_word=$word
  _menu_cut=$(( $#word - ${#${word##*/}} ))
  if [[ $LBUFFER == "$word" ]]; then
    _collect_matches "$word" ''
  elif [[ $cmd == cd ]]; then
    _collect_matches "$word" dirs
  elif [[ $cmd == (cat|cats|open|edit) ]]; then
    _collect_matches "$word" files
    _collect_matches "$word" dirs
  else
    _collect_matches "$word" ''
  fi
}

_in_zle() { zle 2>/dev/null; }

# True when Down has no newer history entry to move to.
_menu_available() {
  (( $#_matches > 1 )) || return 1
  if _in_zle; then
    (( HISTNO == _suggest_hist )) || return 1
  fi
  return 0
}

_menu_clear_marks() {
  (( $#_menu_marks )) || return 0
  # Zsh rewrites these ranges when the line is edited, so match them by tag,
  # or by position on Zsh versions without tags.
  local -a kept
  if (( _menu_tags )); then
    kept=( "${(@)region_highlight:#* memo=_suggest_menu}" )
  else
    kept=( "${(@)region_highlight[1,_menu_kept]}" "${(@)region_highlight[_menu_kept+$#_menu_marks+1,-1]}" )
  fi
  region_highlight=( "${kept[@]}" )
  _menu_marks=()
}

_menu_mark() {
  local -i base=$#LBUFFER
  local mark="$(( base + $1 )) $(( base + $2 )) $3"
  (( _menu_tags )) && mark+=' memo=_suggest_menu'
  _menu_marks+=("$mark")
}

_menu_draw() {
  emulate -L zsh
  local -i cols=$(( ${COLUMNS:-0} > 0 ? COLUMNS : 80 ))
  local -i lines=$(( ${LINES:-0} > 0 ? LINES : 24 ))
  local -i total=$#_matches rows=6 i width=0 indent start w
  (( rows > lines - 4 )) && rows=$(( lines - 4 ))
  (( rows < 1 )) && rows=1
  (( rows > total )) && rows=$total
  (( _menu_index < _menu_top )) && _menu_top=$_menu_index
  (( _menu_index >= _menu_top + rows )) && _menu_top=$(( _menu_index - rows + 1 ))
  (( _menu_top + rows - 1 > total )) && _menu_top=$(( total - rows + 1 ))
  (( _menu_top < 1 )) && _menu_top=1

  local pointer='› ' blank='  ' file label style pad
  [[ $#pointer == 2 ]] || pointer='> '
  local -a labels styles
  for (( i = _menu_top; i < _menu_top + rows; i++ )); do
    file=${_matches[i]}
    label=${(V)${file:t}}
    if [[ -d $file ]]; then
      label+=/
      style=fg=cyan
    elif [[ -x $file ]]; then
      style=fg=green
    else
      style=fg=default
    fi
    if (( ${(m)#label} > cols - 5 )); then
      if (( cols > 12 )); then
        _shorten_label "$label" $(( cols - 5 ))
        label=$REPLY
      else
        label=${label[1,$(( cols > 6 ? cols - 5 : 1 ))]}
      fi
    fi
    labels+=("$label")
    styles+=("$style")
    w=${(m)#label}
    (( w > width )) && width=$w
  done

  # Line the names up under the part of the path being typed.
  local before=${LBUFFER[1,$#LBUFFER-$#_suggest_word+_menu_cut]}
  indent=$(( (${_prompt_width:-0} + ${(m)#before}) % cols - 2 ))
  (( indent + width + 3 < cols )) || indent=$(( cols - width - 4 ))
  (( indent < 0 )) && indent=0
  pad=${(l:indent:: :)}

  local row
  for (( i = 1; i <= rows; i++ )); do
    POSTDISPLAY+=$'\n'$pad
    start=$#POSTDISPLAY
    label=${labels[i]}
    w=$(( width - ${(m)#label} + 1 ))
    if (( _menu_top + i - 1 == _menu_index )); then
      row=$pointer$label${(l:w:: :)}
      POSTDISPLAY+=$row
      _menu_mark $start $#POSTDISPLAY "${styles[i]},standout"
    else
      POSTDISPLAY+="$blank$label"
      _menu_mark $start $#POSTDISPLAY "${styles[i]}"
    fi
  done
  if (( total > rows )); then
    POSTDISPLAY+=$'\n'$pad$blank"$_menu_index/$total"
  fi
  _menu_kept=$#region_highlight
  region_highlight+=( "${_menu_marks[@]}" )
}

# Preview the best match. Let ZLE quote the accepted path.
_suggest() {
  emulate -L zsh
  setopt extendedglob
  POSTDISPLAY=''
  _menu_clear_marks
  local key="$PWD"$'\n'"$LBUFFER"$'\n'"$RBUFFER"
  # Editing the line, or any key the list does not use, closes the list.
  if (( _menu_open )); then
    if [[ $key != "$_suggest_key" ]] || { _in_zle && [[ $LASTWIDGET != (_menu_*|_accept_path) ]]; }; then
      _menu_close
    fi
  fi
  if ! _in_zle || [[ $key != "$_suggest_key" ]]; then
    _find_matches
    _suggest_key=$key
  fi
  _suggest_active=0
  (( $#_matches )) || return 0
  local -i more=0
  _menu_available && more=1
  (( more )) || { (( ! _menu_open )) || _menu_close; }
  if (( _menu_open )); then
    _candidate=${_matches[_menu_index]}
  else
    _candidate=${_matches[1]}
  fi
  local file=$_candidate
  [[ -d $file ]] && file+=/
  POSTDISPLAY=${file[$(( $#_suggest_word + 1 )),-1]}
  [[ -n $POSTDISPLAY || $_candidate != "$_suggest_word" ]] && _suggest_active=1
  if (( _menu_open )); then
    _menu_draw
  elif (( more )); then
    local arrow='↓'
    [[ $#arrow == 1 ]] || arrow='v'
    POSTDISPLAY+=" ($#_matches $arrow)"
  fi
  return 0
}

_insert_candidate() {
  emulate -L zsh
  local word=${LBUFFER##*[[:space:]]}
  local file=$_candidate
  [[ -d $file ]] && file+=/
  _menu_close
  _menu_clear_marks
  # Quote only the suffix so Zsh can still expand the leading tilde.
  if [[ $word == '~' ]]; then
    file='~/'
  elif [[ $word == '~/'* ]]; then
    file=${file#"${HOME%/}"}
    file='~'${(q)file}
  else
    file=${(q)file}
  fi
  LBUFFER=${LBUFFER[1,-1-$#word]}$file
  POSTDISPLAY=''
  _suggest_active=0
  _suggest_key=''
}

_accept_path() {
  if (( _menu_open )); then
    _menu_move 1
    return 0
  fi
  if (( ! _suggest_active )); then
    zle expand-or-complete
    return
  fi
  _insert_candidate
}

_menu_move() {
  local -i total=$#_matches
  _menu_index=$(( (_menu_index - 1 + $1 + total) % total + 1 ))
  _candidate=${_matches[_menu_index]}
  return 0
}

_menu_show() {
  _menu_open=1
  _menu_index=1
  _menu_top=1
  _candidate=${_matches[1]}
  if _in_zle; then
    # Esc is bound only while the list is open, so it adds no delay elsewhere.
    _menu_saved_esc=$(bindkey -L $'\e' 2>/dev/null)
    [[ $_menu_saved_esc == *undefined-key ]] && _menu_saved_esc=''
    bindkey $'\e' _menu_cancel
  fi
  return 0
}

_menu_close() {
  (( _menu_open )) || return 0
  _menu_open=0
  _menu_index=1
  _menu_top=1
  _candidate=${_matches[1]:-}
  if _in_zle; then
    bindkey -r $'\e'
    [[ -z $_menu_saved_esc ]] || eval "$_menu_saved_esc"
  fi
  return 0
}

_menu_reset() {
  _menu_close
  _menu_clear_marks
  _matches=()
  _suggest_active=0
  _suggest_key=''
  POSTDISPLAY=''
}

# Sets REPLY to the widget bound to key $1, or nothing for a macro.
_bound_widget() {
  emulate -L zsh
  local out
  REPLY=''
  out=$(bindkey -L -M main -- "$1" 2>/dev/null) || return 0
  [[ $out == 'bindkey -s'* ]] && return 0
  REPLY=${out##* }
  return 0
}

# Runs a list action while the list is open; otherwise the key keeps its action.
_menu_key() {
  local action=${${WIDGET#_menu_}%_*}
  if (( _menu_open )); then
    case $action in
      next) _menu_move 1 ;;
      prev) _menu_move -1 ;;
      choose) _candidate=${_matches[_menu_index]}; _insert_candidate ;;
    esac
    return 0
  fi
  if [[ $action == next ]]; then
    _suggest
    if _menu_available; then
      _menu_show
      return 0
    fi
  fi
  zle ${_menu_fallback[$WIDGET]} -w
}

_menu_cancel() {
  if (( _menu_open )); then
    _menu_close
  else
    bindkey -r $'\e'
  fi
}

_menu_bind() {
  emulate -L zsh
  local spec action k name
  local -i n=0
  for spec in next:$'\e[B' next:$'\eOB' next:$'\x0e' \
      prev:$'\e[A' prev:$'\eOA' prev:$'\x10' \
      choose:$'\r' choose:$'\n' choose:$'\e[C' choose:$'\eOC'; do
    (( ++n ))
    action=${spec%%:*}
    k=${spec#*:}
    name=_menu_${action}_$n
    _bound_widget "$k"
    [[ -n $REPLY && $REPLY != "$name" ]] || continue
    _menu_fallback[$name]=$REPLY
    zle -N $name _menu_key
    bindkey -M main -- "$k" $name
  done
  return 0
}

zle -N _accept_path
zle -N _menu_cancel
