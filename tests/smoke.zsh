#!/bin/zsh
set -eu
cd "${0:A:h:h}"
export ZDOTDIR=$PWD/shell
source ./shell/.zshrc
[[ $aliases[grep] == bgrep && $aliases[awk] == bawk2 && $aliases[jq] == bjq ]]
[[ $(grep namespace main.blood) == *'namespace terminal'* ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'print -u2 "smoke.zsh:$LINENO failed"' ZERR
cd "$tmp"
touch 'MyProject notes.txt'
LBUFFER='cat myp'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'roject notes.txt' ]]
_accept_path
[[ $LBUFFER == 'cat MyProject\ notes.txt' ]]
mkdir 'UniqueFolder'
touch 'UniqueFile.txt'
LBUFFER='cd uniq'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'ueFolder/' && $_candidate == UniqueFolder ]]
LBUFFER='cat uniq'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'ueFile.txt (2 '* && $_candidate == UniqueFile.txt && ${_matches[2]} == UniqueFolder ]]
LBUFFER='open uniq'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'ueFile.txt (2 '* && $_candidate == UniqueFile.txt && ${_matches[2]} == UniqueFolder ]]
LBUFFER='edit uniq'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'ueFile.txt (2 '* && $_candidate == UniqueFile.txt && ${_matches[2]} == UniqueFolder ]]
LBUFFER='cats uniq'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'ueFile.txt (2 '* && $_candidate == UniqueFile.txt && ${_matches[2]} == UniqueFolder ]]
LBUFFER='cd uniquef'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'older/' && $_candidate == UniqueFolder ]]
LBUFFER='cat uniquefo'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'lder/' && $_candidate == UniqueFolder ]]
mkdir -p nested
print nested > nested/item.txt
LBUFFER='cat nested/i'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == 'tem.txt' && $_candidate == nested/item.txt ]]
LBUFFER='cd nested'
RBUFFER=''
_suggest
[[ $POSTDISPLAY == / && $_candidate == nested ]]
(
  export HOME="$tmp/home space"
  mkdir -p "$HOME/Projects"
  touch "$HOME/Projects/My notes.txt" "$HOME/Profile"
  LBUFFER='cd ~'
  _suggest
  [[ $POSTDISPLAY == / ]]
  _accept_path
  [[ $LBUFFER == 'cd ~/' ]]
  LBUFFER+='pr'
  _suggest
  [[ $POSTDISPLAY == 'ojects/' ]]
  _accept_path
  [[ $LBUFFER == 'cd ~/Projects/' ]]
  LBUFFER='cat ~/Projects/my'
  _suggest
  [[ $POSTDISPLAY == ' notes.txt' ]]
  _accept_path
  [[ $LBUFFER == 'cat ~/Projects/My\ notes.txt' ]]
  LBUFFER='open ~/Pr'
  _suggest
  [[ $POSTDISPLAY == 'ofile (2 '* ]]
  _menu_show
  _menu_move 1
  _insert_candidate
  [[ $LBUFFER == 'open ~/Projects/' ]]
)
# Same-case matches come first, each group in alphabetical order.
_rank_names a ABC abd abcd
[[ ${(j:,:)reply} == abcd,abd,ABC ]]
_rank_names A abc ABC
[[ ${(j:,:)reply} == ABC,abc ]]
_rank_names a abc ABC
[[ ${(j:,:)reply} == abc,ABC ]]
_rank_names a ABC
[[ ${(j:,:)reply} == ABC ]]
mkdir -p picks/Zeta picks/zulu picks/zap picks/zap/Inner picks/zap/inbox
touch picks/Zed.txt picks/zip.txt
LBUFFER='cd picks/z'
_suggest
[[ ${(j:,:)${_matches:t}} == zap,zulu,Zeta && $POSTDISPLAY == 'ap/ (3 '* ]]
LBUFFER='cd picks/Z'
_suggest
[[ ${(j:,:)${_matches:t}} == Zeta,zap,zulu ]]
LBUFFER='cat picks/z'
_suggest
[[ ${(j:,:)${_matches:t}} == zip.txt,Zed.txt,zap,zulu,Zeta ]]
LBUFFER='cd picks/zap/I'
_suggest
[[ $_candidate == picks/zap/Inner && $POSTDISPLAY == 'nner/ (2 '* ]]
LBUFFER='cd picks/z'
_suggest
_menu_show
[[ $_candidate == picks/zap ]]
_accept_path
[[ $_candidate == picks/zulu && $LBUFFER == 'cd picks/z' ]]
_suggest
[[ $POSTDISPLAY == 'ulu/'$'\n'*zap/*zulu/*Zeta/ && ${#region_highlight} == 3 ]]
_menu_move 1
_menu_move 1
[[ $_candidate == picks/zap ]]
_menu_move -1
_insert_candidate
[[ $LBUFFER == 'cd picks/Zeta/' && $_menu_open == 0 && ${#region_highlight} == 0 ]]
mkdir picks/many picks/many/m{1..9}
LBUFFER='cd picks/many/m'
_suggest
_menu_show
_menu_move -1
_suggest
[[ $POSTDISPLAY == *'9/9' && $POSTDISPLAY != *m1/* && $POSTDISPLAY == *m9/* ]]
LBUFFER='cd picks/many/m1'
_suggest
[[ $_menu_open == 0 && ${#region_highlight} == 0 && $POSTDISPLAY == / ]]
_location >/dev/null
[[ ${_items[$_serial]} == "$PWD" ]]
crumb=${_crumbs[-1]}
[[ $_prompt_width -eq $(( ${${(s.:.)crumb}[2]} + 2 )) ]]
report=$(_report_tab)
[[ $report == *$'\e]7;file://localhost/'* ]]
_encode_path $'/a b/caf\xc3\xa9~x_y.z-1%'
[[ $REPLY == '/a%20b/caf%C3%A9~x_y.z-1%25' ]]
[[ $report == *$'\e]2;'"${PWD:t}"$'\e\\' ]]
mkdir 'Example folder'
builtin cd 'Example folder'
_location >/dev/null
[[ ${_items[$((_serial - 1))]} == "$tmp" ]]
report=$(_report_tab)
[[ $report == *$'\e]2;Example folder\e\\' ]]
[[ $report == *'/Example%20folder'$'\e\\'* ]]
[[ $(_folder_name) == 'Example folder' ]]
_location >/dev/null
[[ $PROMPT != *'%F{202}'* ]]
git -C "$tmp" init -q
builtin cd "$tmp"
_location >/dev/null
[[ $PROMPT == *'%F{202}'* ]]
[[ $PROMPT == *$'\uec6f'* ]]
branch=$(command git symbolic-ref --short HEAD)
[[ $PROMPT == *"$branch"* ]]
crumb=${_crumbs[-1]}
[[ $_prompt_width -eq $(( ${${(s.:.)crumb}[2]} + 5 + $#branch )) ]]
[[ $PROMPT == *'·'* ]]
[[ $PROMPT == *$'\uec6f %F{202}'"$branch"* ]]
[[ $PROMPT != *' >'* ]]
print hi > "$tmp/file"
command git -C "$tmp" add file
command git -C "$tmp" -c user.email=t@t -c user.name=t commit -q -m init
command git -C "$tmp" checkout -q --detach
_location >/dev/null
short=$(command git -C "$tmp" rev-parse --short HEAD)
[[ $PROMPT == *'%F{202}'* && $PROMPT == *"$short"* ]]
command git -C "$tmp" remote add origin git@github-ads:example/demo.git
_location >/dev/null
[[ $PROMPT == *'%F{202}'* && $PROMPT == *"$short"* ]]
builtin cd "$tmp"
[[ $(command pwd) == "$PWD" ]]
[[ $(pwd) == "$PWD" ]]
_pwd_line >/dev/null
[[ ${_items[$_serial]} == "$PWD" ]]
[[ $PWD == / || ${_items[$((_serial - 1))]} == "${PWD:h}" ]]
pwd_plain=$(_pwd_line | sed $'s/\e\\[[0-9;]*m//g')
[[ $pwd_plain == "$PWD" ]]
TERMINAL_NATIVE=1 pwd_native=$(_pwd_line)
[[ $pwd_native == *$'\e]8;;item:'* ]]
unset TERMINAL_NATIVE
mkdir "$tmp/listing" "$tmp/listing/zeta"
touch "$tmp/listing/"{alpha,bravo,charlie,delta,echo}
long_name=foxtrot-${(l:60::x:):-}-end.txt
touch "$tmp/listing/$long_name"
COLUMNS=60
listing=$(_short_listing '' "$tmp/listing" | sed $'s/\e\\[[0-9;]*m//g')
{ _short_listing '' "$tmp/listing" >/dev/null; listing_rows=("${_rows[@]}"); }
listing_lines=("${(@f)listing}")
(( $#listing_rows > 1 && $#listing_rows < 7 && $#listing_rows == $#listing_lines ))
[[ $listing_lines[1] == 'zeta/ '* && $listing_lines[2] == 'alpha '* ]]
[[ $listing == *'foxtrot-'*'-end.txt'* && $listing != *"$long_name"* ]]
seen=0
for (( row = 1; row <= $#listing_rows; row++ )); do
  (( ${(m)#listing_lines[row]} < COLUMNS ))
  for span in ${=listing_rows[row]}; do
    hit=( ${(s.:.)span} )
    shown=${listing_lines[row][hit[1],hit[2]]}
    target=${_items[$hit[3]]}
    shown=${shown%/}
    [[ ${target:t} == "${shown[1,5]}"* ]]
    (( ++seen ))
  done
done
(( seen == 7 ))
listing=$(_short_listing 1a "$tmp/listing" | sed $'s/\e\\[[0-9;]*m//g')
listing_lines=("${(@f)listing}")
[[ $#listing_lines == 9 && $listing_lines[1] == ./ && $listing_lines[3] == 'zeta/' && $listing_lines[9] == "$long_name" ]]
TERMINAL_NATIVE=1 listing=$(_short_listing '' "$tmp/listing")
[[ $listing == *$'\e]8;;item:'* ]]
TERMINAL_NATIVE=''
[[ $functions[edit] == *'open "$@"'* ]]
[[ $functions[cats] == *'/.blood/bin/cats'* ]]
[[ $functions[files] == *FILES_CD_FILE* ]]
[[ $(help) == *'Commands: '* && $(help files) == *F1* && $(help rename) == *Rename* ]]
# Redirected so that a real terminal does not open the interactive help screen.
! help no-such-topic-here </dev/null >/dev/null 2>&1
[[ -x $_terminal_root/.blood/bin/files ]]
[[ $("$_terminal_root/.blood/bin/files" --help) == *'Usage: files'* ]]
print 'fn main() {}' > main.blood
[[ $(cats main.blood) == *'fn main() {}'* ]]
print -n -- $'\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00\x90wS\xde\x00\x00\x00\x0cIDATx\x9cc\xf8\xcf\xc0\x00\x00\x00\x03\x00\x01\x18\xdd\x8d\xb4\x00\x00\x00\x00IEND\xaeB`\x82' > dot.png
cats dot.png >/dev/null
print 'Shell checks passed'
