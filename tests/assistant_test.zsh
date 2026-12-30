emulate -L zsh
set -eu
source "${0:A:h:h}/shell/assistant.zsh"
_next_proposal '$TZ=UTC date +%Y-%m-%d %H:%M:%S'
read -rz queued
[[ $queued == "TZ=UTC date '+%Y-%m-%d %H:%M:%S'" ]] || exit 1
for input in '$ps -ef | grep java' '$ ps -ef | grep java'; do
  _next_proposal "$input"
  read -rz queued
  [[ $queued == 'ps -ef | grep java' ]] || exit 1
done
for input in '$HOME/bin/tool' '$(pwd)' 'echo $HOME'; do
  _next_proposal "$input"
  read -rz queued
  [[ $queued == "$input" ]] || exit 1
done
for proposal in 'rm file' 'mv a b' 'ls > file' 'pwd; touch file' 'grep -n -- foo -' 'ls $(touch bad)'; do
  _next_proposal "$proposal"
  read -rz queued
  [[ $queued == "$proposal" ]] || exit 1
done
for input in pwd ls "cd .." "grep -n -- ask assistant.zsh"; do
  _next_proposal "$input"
  read -rz queued
  [[ $queued == "$input" ]] || exit 1
done
if _next_proposal $'ls\nrm file'; then exit 1; fi

# Simulate the accept widget without opening the terminal UI.
local XDG_CACHE_HOME=$(mktemp -d)
trap 'rm -rf -- "$XDG_CACHE_HOME"' EXIT
zle() { :; }
BUFFER='how many files in current directory'
_next_accept_line
[[ $BUFFER == 'how many files in current directory' ]] || exit 1
mkdir -p "$XDG_CACHE_HOME/next-terminal/qwen"
touch "$XDG_CACHE_HOME/next-terminal/qwen/enabled"
if _next_ask_enabled; then exit 1; fi
[[ $(ask status) == "Ask off" ]] || exit 1
touch "$XDG_CACHE_HOME/next-terminal/qwen/enabled" "$XDG_CACHE_HOME/next-terminal/qwen/Qwen3.5-0.8B-Q4_K_M.gguf"
print x > "$XDG_CACHE_HOME/next-terminal/qwen/Qwen3.5-0.8B-Q4_K_M.gguf"
[[ $(ask status) == 'Ask enabled. Model unavailable.'* ]] || exit 1
_next_accept_line
[[ $BUFFER == "ask 'how many files in current directory'" ]] || exit 1
BUFFER='ls -a'
_next_accept_line
[[ $BUFFER == 'ls -a' ]] || exit 1
_next_generate /bin/sh -c 'echo diagnostic >&2; echo pwd'
[[ $result == pwd ]] || exit 1
if _next_generate /usr/bin/false; then exit 1; fi
BUFFER='find java file with main class'
_next_accept_line
[[ $BUFFER == "ask 'find java file with main class'" ]] || exit 1
BUFFER='find . -type f'
_next_accept_line
[[ $BUFFER == 'find . -type f' ]] || exit 1
local OSTYPE=darwin25
[[ $(_next_system_prompt) == *'OS: macOS'*"Shell: zsh $ZSH_VERSION"*"$PWD"* ]] || exit 1
OSTYPE=linux-gnu
[[ $(_next_system_prompt) == *'OS: Linux'* ]] || exit 1
if _next_inspect 'files; touch bad'; then exit 1; fi
[[ ! -e bad ]] || exit 1
_next_runtime() { :; }
_next_generate() {
  result='{"choices":[{"finish_reason":"stop","message":{"content":"CLARIFICATION_REQUIRED"}}]}'
}
[[ $(ask "do something") == CLARIFICATION_REQUIRED ]] || exit 1
_next_generate() {
  result='{"choices":[{"finish_reason":"stop","message":{"content":"bash -c \"ps aux | head -5\""}}]}'
}
ask "list processes"
read -rz queued
[[ $queued == 'ps aux | head -5' ]] || exit 1
OSTYPE=darwin25
[[ $(_next_system_prompt) == *'BSD utilities'*'Avoid GNU long options'* ]] || exit 1
