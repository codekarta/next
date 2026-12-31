#!/bin/zsh
# Checks the updater against a fake release served from local files.
set -eu
root=${0:A:h:h}
tmp=$(mktemp -d)
tmp=${tmp:A}
trap 'zpty -d sh 2>/dev/null; chmod -R u+w "$tmp"; rm -rf "$tmp"' EXIT
trap 'print -u2 "update_test.zsh:$LINENO failed"' ZERR
unset ZDOTDIR TERMINAL_ZDOTDIR TERMINAL_NATIVE TERMINAL_OPEN_FILES TERMINAL_VERSION TERMINAL_CACHE XDG_CACHE_HOME XDG_CONFIG_HOME NEXT_LOAD_SHELL_RC
zmodload zsh/zpty zsh/zselect zsh/datetime

os=$(uname -s)
arch=$(uname -m)
if [[ $arch == arm64 ]]; then arch=aarch64; fi
if [[ $os != Darwin && ( $os != Linux || ( $arch != x86_64 && $arch != aarch64 ) ) ]]; then
  print 'update_test: skipped on this system'
  exit 0
fi

export HOME=$tmp/home TERMINAL_NORC=1
export NEXT_LATEST_BASE=file://$tmp/rel NEXT_DOWNLOAD_BASE=file://$tmp/rel
mkdir -p $HOME $tmp/rel $tmp/apps
state=$HOME/.cache/next-terminal/update

# Builds a small installed copy and leaves its root in REPLY.
tree() { # $1 = folder, $2 = version
  local t=$1
  if [[ $os == Darwin ]]; then
    mkdir -p $1/Contents/MacOS $1/Contents/Resources
    cp /usr/bin/true $1/Contents/MacOS/Next
    print -r -- '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Next</string><key>CFBundleIdentifier</key><string>test.next.update</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > $1/Contents/Info.plist
    t=$1/Contents/Resources/next
  fi
  mkdir -p $t/shell $t/.blood/bin
  print $2 > $t/VERSION
  cp $root/packaging/next $t/next
  cp $root/packaging/update.sh $t/update
  chmod +x $t/next
  cp $root/shell/*.zsh $root/shell/.zshrc $t/shell/
  cp $root/.blood/names $t/.blood/
  cp $root/.blood/bin/git-icon $t/.blood/bin/ 2>/dev/null || true
  [[ $os != Darwin ]] || codesign --force --sign - $1 2>/dev/null
  REPLY=$t
}
sum() { if (( $+commands[sha256sum] )); then sha256sum "$@"; else shasum -a 256 "$@"; fi }
release() {
  local v=$1 d=$tmp/build-$1
  mkdir -p $d $tmp/rel/v$v
  if [[ $os == Darwin ]]; then
    tree $d/Next.app $v
    file=next-terminal-$v-macos-arm64.dmg
    hdiutil create -quiet -volname Next -srcfolder $d -ov $tmp/rel/v$v/$file
  else
    tree $d/next-terminal-$v-linux-$arch $v
    file=next-terminal-$v-linux-$arch.tar.gz
    tar -C $d -czf $tmp/rel/v$v/$file ${file%.tar.gz}
  fi
  (cd $tmp/rel/v$v && sum $file) > $tmp/rel/SHA256SUMS
}
fresh() {
  rm -rf $tmp/apps/*(N) $HOME/.cache $HOME/.config
  if [[ $os == Darwin ]]; then tree "$tmp/apps/My Next.app" 1.9.0; else tree $tmp/apps/next-terminal 1.9.0; fi
  app=$REPLY
}
now() { REPLY=$(< $app/VERSION); }
expect() {
  local out
  out=$($app/next "$@" 2>&1) || true
  if [[ $out != *"$want"* ]]; then print -u2 -- "next $* => [$out], wanted [$want]"; return 1; fi
}
auto() { /bin/sh $app/update auto > $tmp/log 2>&1; }
clean() { local -a left=( $tmp/apps/.next-terminal-update.*(N) ); (( $#left == 0 )) && [[ ! -e $state/lock ]]; }

release 1.10.0
fresh

# A manual check compares versions numerically and installs nothing.
want='Next 1.10.0 is available (you have 1.9.0)' expect --check-update
now; [[ $REPLY == 1.9.0 ]]
if $app/next --update extra 2>/dev/null; then false; fi
if $app/next --auto-update maybe 2>/dev/null; then false; fi

# off and notify never install.
want='are off' expect --auto-update off
auto; now; [[ $REPLY == 1.9.0 ]]
want='tells you' expect --auto-update notify
auto; now; [[ $REPLY == 1.9.0 && $(< $state/available) == 1.10.0 ]]
(( $(< $state/next-check) > EPOCHSECONDS + 80000 ))
want='are on' expect --auto-update on

# A damaged download changes nothing and falls back to a notice.
cp $tmp/rel/v1.10.0/$file $tmp/good
print bad >> $tmp/rel/v1.10.0/$file
rm -f $state/available
if auto; then false; fi
now; [[ $REPLY == 1.9.0 && $(< $state/available) == 1.10.0 ]]
want='checksum mismatch' expect --update
clean
cp $tmp/good $tmp/rel/v1.10.0/$file

# Only one update runs at a time.
mkdir $state/lock; print $$ > $state/lock/pid
want='already in progress' expect --update
rm -rf $state/lock

screen=''
await() {
  local chunk
  local -F end=$(( EPOCHREALTIME + 30 ))
  while (( EPOCHREALTIME < end )); do
    while zpty -r sh chunk 2>/dev/null; do screen+=$chunk; done
    [[ $screen == *$1* ]] && return 0
    zselect -t 5 || true
  done
  print -u2 -- "timed out waiting for $1: ${(V)screen} $(cat $state/log 2>/dev/null)"
  return 1
}
open_shell() {
  screen=''
  zpty -b sh "cd ${(q)HOME}; stty rows 30 cols 120; TERM=xterm-256color ZDOTDIR=${(q)app}/shell zsh -i"
  await $'\e[?2004h'
}

# The shell starts the automatic update, which replaces this copy where it is.
# The prompt reports it once, without waiting for input.
[[ $os != Darwin ]] || xattr -w com.apple.quarantine '0081;00000000;Safari;' $tmp/rel/v1.10.0/$file
rm -rf $state
open_shell
await 'Next 1.10.0 is installed.'
zpty -w -n sh $'next --check-update\r'
await 'Restart Next to use it.'
zpty -d sh
now; [[ $REPLY == 1.10.0 && ! -e $state/available ]]
clean
if [[ $os == Darwin ]]; then
  [[ $(xattr -r "$tmp/apps/My Next.app") != *com.apple.quarantine* ]]
fi
want='Next 1.10.0 is up to date' expect --check-update
want='Next 1.10.0 is up to date' expect --update
TERMINAL_VERSION=1.9.0 want='Restart Next' expect --check-update

# Older releases are ignored.
print 2.0.0 > $app/VERSION
want='Next 2.0.0 is up to date' expect --update

# Without a connection the check fails and retries within the hour.
fresh
NEXT_LATEST_BASE=file://$tmp/missing want='could not check' expect --check-update
if NEXT_LATEST_BASE=file://$tmp/missing auto; then false; fi
(( $(< $state/next-check) <= EPOCHSECONDS + 3600 ))

# A folder that cannot be written is only announced.
chmod a-w $tmp/apps
if [[ ! -w $tmp/apps ]]; then
  auto; now; [[ $REPLY == 1.9.0 && $(< $state/available) == 1.10.0 ]]
  want='do not have permission' expect --update
fi
chmod u+w $tmp/apps

want='Installed Next 1.10.0' expect --update
now; [[ $REPLY == 1.10.0 ]]

fresh
$app/next --auto-update notify >/dev/null
open_shell
await 'Next 1.10.0 is available.'
zpty -d sh
open_shell
zpty -w -n sh $'print mark-$((40+2))\r'
await mark-42
[[ $screen != *'is available'* ]]
zpty -d sh
print 'update tests passed'
