# OSC 8 spans carry session-local handles, never shell source.
typeset -gA _items
typeset -gi _serial=0 _prompt_width=0
typeset -ga _crumbs _rows
_register_item() {
  (( ++_serial ))
  _items[$_serial]=$1
  if (( _serial > 10000 )); then
    unset "_items[$(( _serial - 10000 ))]"
  fi
}
_folder_name() {
  if [[ $PWD == / ]]; then
    print -r -- /
  elif [[ $PWD == $HOME ]]; then
    print -r -- '~'
  else
    print -r -- ${PWD:t}
  fi
}
_encode_path() {
  emulate -L zsh
  # Work in bytes, and avoid the name `path`, which is Zsh's PATH array.
  setopt nomultibyte
  local dir=$1 out='' c hex
  local -i i
  for (( i = 1; i <= $#dir; i++ )); do
    c=$dir[i]
    if [[ $c == [A-Za-z0-9/._~-] ]]; then
      out+=$c
    else
      printf -v hex '%%%02X' "'$c"
      out+=$hex
    fi
  done
  REPLY=$out
}
_report_tab() {
  local folder
  folder=$(_folder_name)
  folder=${folder//[$'\e\a\x00-\x1f\x7f']/}
  _encode_path "$PWD"
  print -n -- $'\e]7;file://localhost'"$REPLY"$'\e\\'
  print -n -- $'\e]2;'"$folder"$'\e\\'
}
_location() {
  local dir=$PWD label part prefix='' branch
  # Folder names in the prompt must stay literal.
  unsetopt promptsubst promptbang
  local -a parts
  _crumbs=()
  _report_tab
  if [[ $dir == "$HOME" || $dir == "$HOME/"* ]]; then
    prefix=$HOME
    parts=('~' ${(s:/:)${dir#$HOME}})
  else
    parts=('/' ${(s:/:)dir})
  fi
  PROMPT='%F{cyan}'
  # The native window draws a divider above each marked prompt. Keeping the mark
  # inside the prompt restores it whenever Zsh redraws, as after Ctrl-L.
  [[ ${TERMINAL_NATIVE:-} != 1 ]] || PROMPT=$'%{\e]133;A\e\\%}'$PROMPT
  local -i x=1
  for part in "${parts[@]}"; do
    if (( x > 1 )); then
      [[ $prefix == / ]] || { PROMPT+=/; (( ++x )); }
      prefix=${prefix%/}/$part
    elif [[ -z $prefix ]]; then
      prefix=/
    fi
    _register_item "$prefix"
    label=${(V)part}
    _crumbs+=("$x:$((x + $#label - 1)):$_serial")
    (( x += $#label ))
    if [[ ${TERMINAL_NATIVE:-} != 1 ]]; then
      PROMPT+="${label//\%/%%}"
      continue
    fi
    PROMPT+=$'%{\e]8;;item:'"$_serial"$'\e\\%}'"${label//\%/%%}"$'%{\e]8;;\e\\%}'
  done
  PROMPT+='%f'
  # Visible columns only. OSC 8 and color escapes must not affect click row math.
  local -i width=$(( x - 1 ))
  if command git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    branch=$(command git symbolic-ref --short HEAD 2>/dev/null || command git rev-parse --short HEAD 2>/dev/null)
    PROMPT+="%F{8}·%f%F{202}"$'\uec6f'" %F{202}${branch//\%/%%}%f"
    (( width += 3 + $#branch ))
  fi
  if (( $+functions[_next_ask_enabled] )) && _next_ask_enabled; then
    if _next_ask_ready; then
      PROMPT+=" %F{green}ask:on%f"
      (( width += 7 ))
    else
      PROMPT+=" %F{yellow}ask:idle%f"
      (( width += 9 ))
    fi
  fi
  PROMPT+='%F{green}>%f '
  (( width += 2 ))
  _prompt_width=$width
}
typeset -gi _terminal_ran=0
_terminal_precmd() {
  local code=$?
  # Report how the last command ended, so a failure gets a red divider below it.
  # An empty Enter runs nothing and must not repeat the previous status.
  if (( _terminal_ran )); then
    builtin print -rn -- $'\e]133;D;'"$code"$'\e\\'
    _terminal_ran=0
  fi
  _location
  # A plain ls ends immediately above this prompt.
  [[ ${_listing_dir:-} == "$PWD" ]] || _rows=()
  (( ! ${+functions[_terminal_update_precmd]} )) || _terminal_update_precmd
}
_terminal_preexec() {
  [[ ${TERMINAL_NATIVE:-} != 1 ]] || _terminal_ran=1
  _rows=()
  _listing_dir=''
}
precmd_functions+=(_terminal_precmd)
preexec_functions+=(_terminal_preexec)

# Pair system long output with its matching single-column listing. Keep
# permissions, dates, owners and symlink targets outside the clickable span.
_long_listing() {
  local flags=$1 dir=${2:-.} name line prefix suffix file
  local -a names lines
  local -i i=0 x
  names=( "${(@f)$(/bin/ls -1q"${flags//l/}" -- "$dir")}" )
  lines=( "${(@f)$(/bin/ls -q"$flags" -- "$dir")}" ) || return
  _rows=()
  _listing_dir=$PWD
  for line in "${lines[@]}"; do
    _rows+=('')
    if [[ $line == 'total '* ]]; then
      print -r -- "$line"
      continue
    fi
    (( ++i ))
    name=${names[i]:-}
    file=${dir:a}/$name
    suffix=''
    [[ ! -L $file ]] || suffix=" -> $(readlink "$file")"
    if [[ -z $name || $line != *" $name$suffix" || ! -e $file && ! -L $file ]]; then
      print -r -- "$line"
      continue
    fi
    prefix=${line%"$name$suffix"}
    x=$(( $#prefix + 1 ))
    _register_item "$file"
    _rows[-1]="$x:$((x + $#name - 1)):$_serial"
    print -rn -- "$prefix"
    _print_item "$name" 39
    print -r -- "$suffix"
  done
}
_print_item() {
  [[ ${TERMINAL_NATIVE:-} != 1 ]] || print -rn -- $'\e]8;;item:'"$_serial"$'\e\\'
  print -rn -- $'\e['"${2}m$1"$'\e[0m'
  [[ ${TERMINAL_NATIVE:-} != 1 ]] || print -rn -- $'\e]8;;\e\\'
}

# Print $PWD as clickable path components. Slashes stay outside each span.
_pwd_line() {
  local dir=$PWD prefix='' part label
  local -a parts
  parts=('/' ${(s:/:)dir})
  _rows=()
  _listing_dir=$PWD
  _rows+=('')
  local -i x=1
  for part in "${parts[@]}"; do
    if (( x > 1 )); then
      [[ $prefix == / ]] || { print -n -- $'\e[36m/\e[0m'; (( ++x )); }
      prefix=${prefix%/}/$part
    elif [[ -z $prefix ]]; then
      prefix=/
    fi
    _register_item "$prefix"
    label=${(V)part}
    _rows[-1]+="$x:$((x + $#label - 1)):$_serial "
    _print_item "$label" 36
    (( x += $#label ))
  done
  print
}

# Keep pipes, redirects, and pwd flags on the builtin path printer.
pwd() {
  if [[ ! -t 1 || $# -gt 0 ]]; then
    builtin pwd "$@"
    return
  fi
  _pwd_line
}

# Preserve the platform ls for formatted listings, pipes and scripts.
ls() {
  local flags='' arg
  for arg in "$@"; do
    [[ $arg == -[laAhtrS1]* && $arg != *[^laAhtrS1-]* ]] || break
    flags+=${arg#-}
  done
  if [[ -t 1 && $flags == *l* && $# -le 2 && ( $# == 1 || -d $2 ) ]]; then
    _long_listing "$flags" "${2:-.}"
    return
  fi
  local dir=''
  flags=''
  if [[ -t 1 ]]; then
    for arg in "$@"; do
      if [[ -z $dir && $arg == -[aA1]* && $arg != *[^aA1-]* && $arg != --* ]]; then
        flags+=${arg#-}
      elif [[ -z $dir && $arg != -* && -d $arg ]]; then
        dir=$arg
      else
        command ls "$@"
        return
      fi
    done
    _short_listing "$flags" "${dir:-.}"
    return
  fi
  command ls "$@"
}

# Find the fewest rows that fit _fit_widths into columns filled top to bottom.
# Sets _fit_rows and _fit_cols (one width per column).
_fit_columns() {
  local -i avail=$1 gap=$2 n=$#_fit_widths sum=0 w i start stop total used prev=0 cols
  local -a widths
  for w in "${_fit_widths[@]}"; do (( sum += w + gap )); done
  local -i rows=$(( (sum + avail + gap - 1) / (avail + gap) ))
  (( rows < 1 )) && rows=1
  while (( rows < n )); do
    cols=$(( (n + rows - 1) / rows ))
    if (( cols != prev )); then
      prev=$cols
      widths=()
      total=$(( -gap ))
      for (( start = 1; start <= n; start += rows )); do
        stop=$(( start + rows - 1 ))
        (( stop > n )) && stop=$n
        used=0
        for (( i = start; i <= stop; i++ )); do
          (( _fit_widths[i] > used )) && used=$_fit_widths[i]
        done
        widths+=($used)
        (( total += used + gap ))
        (( total > avail )) && break
      done
      if (( total <= avail )); then
        _fit_rows=$rows
        _fit_cols=("${widths[@]}")
        return
      fi
    fi
    # Skip row counts that leave the same number of columns.
    if (( cols <= 1 )); then
      break
    fi
    rows=$(( (n + cols - 2) / (cols - 1) ))
  done
  _fit_rows=$n
  _fit_cols=()
}

# Shorten $1 to at most $2 cells, keeping its start and end. Sets REPLY.
_shorten_label() {
  local s=$1 mark='…'
  local -i limit=$2 keep tail head w
  [[ $#mark == 1 ]] || mark='~'
  keep=$(( limit - 1 ))
  tail=$(( keep * 2 / 5 ))
  head=$(( keep - tail ))
  local left=${s[1,head]} right=${s[-tail,-1]}
  while (( ${(m)#left} > head )); do left=${left[1,-2]}; done
  while (( ${(m)#right} > tail )); do right=${right[2,-1]}; done
  # Keep combining marks with the character they belong to.
  while [[ -n $right ]]; do
    w=${(m)#right[1]}
    (( w == 0 )) || break
    right=${right[2,-1]}
  done
  REPLY=$left$mark$right
}

# Clickable listing: folders first, then files, filled down each column.
_short_listing() {
  emulate -L zsh
  local flags=$1 dir=${2:a} file label color out='' spans pad
  local -a files folders others labels colors widths _fit_widths _fit_cols full_cols
  local -i i r c x n longest=0 _fit_rows full_rows cap gap=2
  local -i avail=$(( (COLUMNS > 0 ? COLUMNS : 80) - 1 ))
  if [[ $flags == *[aA]* ]]; then
    files=("$dir"/*(DN))
    [[ $flags == *a* ]] && files=("$dir/." "$dir/.." "${files[@]}")
  else
    files=("$dir"/*(N))
  fi
  _rows=()
  _listing_dir=$PWD
  for file in "${files[@]}"; do
    if [[ -d $file ]]; then folders+=("$file"); else others+=("$file"); fi
  done
  files=("${folders[@]}" "${others[@]}")
  n=$#files
  for (( i = 1; i <= n; i++ )); do
    file=${files[i]}
    label=${(V)${file:t}}
    if (( i <= $#folders )); then
      label+=/
      color=36
    elif [[ -x $file ]]; then
      color=32
    else
      color=39
    fi
    labels+=("$label")
    colors+=($color)
    widths+=(${(m)#label})
    (( widths[i] > longest )) && longest=widths[i]
  done

  if [[ $flags == *1* ]] || (( n == 0 )); then
    _fit_rows=$n
  else
    _fit_widths=("${widths[@]}")
    _fit_columns $avail $gap
    # Aim for three columns on a normal window and two on a narrow one.
    cap=$(( avail >= 80 ? (avail - 2*gap) / 3 : (avail - gap) / 2 ))
    (( cap > 40 )) && cap=40
    (( cap < 20 )) && cap=20
    if (( _fit_rows > 1 && longest > cap )); then
      full_rows=$_fit_rows
      full_cols=("${_fit_cols[@]}")
      _fit_widths=()
      for i in "${widths[@]}"; do _fit_widths+=($(( i > cap ? cap : i ))); done
      _fit_columns $avail $gap
      if (( _fit_rows < full_rows && $#_fit_cols > 1 )); then
        for (( i = 1; i <= n; i++ )); do
          (( widths[i] > cap )) || continue
          _shorten_label "${labels[i]}" $cap
          labels[i]=$REPLY
          widths[i]=${(m)#REPLY}
        done
      else
        _fit_rows=$full_rows
        _fit_cols=("${full_cols[@]}")
      fi
    fi
  fi

  local open='' close=''
  if [[ ${TERMINAL_NATIVE:-} == 1 ]]; then
    open=$'\e]8;;item:'
    close=$'\e]8;;\e\\'
  fi
  local -i ncols=$(( $#_fit_cols ? $#_fit_cols : 1 ))
  for (( r = 1; r <= _fit_rows; r++ )); do
    x=1
    spans=''
    for (( c = 0; c < ncols; c++ )); do
      i=$(( c * _fit_rows + r ))
      (( i <= n )) || break
      _register_item "${files[i]}"
      spans+="$x:$(( x + widths[i] - 1 )):$_serial "
      [[ -z $open ]] || out+=$open$_serial$'\e\\'
      out+=$'\e['"${colors[i]}m${labels[i]}"$'\e[0m'"$close"
      if (( c + 1 < ncols && i + _fit_rows <= n )); then
        pad=${(l:$(( _fit_cols[c+1] + gap - widths[i] )):: :)}
        out+=$pad
        (( x += _fit_cols[c+1] + gap ))
      fi
    done
    _rows+=("$spans")
    out+=$'\n'
  done
  (( n )) || out=$'\n'
  print -rn -- "$out"
}

_visit() {
  local dest=${_items[$1]:-}
  [[ -n $dest ]] || return 0
  if [[ -d $dest ]]; then
    builtin cd -- "$dest" || return
    _rows=()
    _location
    zle reset-prompt
  else
    zle -I
    _disable_click
    open "$dest" </dev/tty
    zle reset-prompt
    [[ $TERMINAL_NATIVE != 1 ]] || _enable_click
  fi
}
# Always succeeds, like `_mouse`, so a click never rings the bell.
_item_click() {
  _handle_item_click || builtin true
}
_handle_item_click() {
  local id='' ch
  while read -rk1 -t 0.1 ch; do
    [[ $ch == '~' ]] && break
    [[ $ch == [0-9] && $#id -lt 20 ]] || return
    id+=$ch
  done
  [[ $ch == '~' && $id == <-> ]] && _visit "$id"
}
zle -N _item_click
bindkey $'\e[>' _item_click
