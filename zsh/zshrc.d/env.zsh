# Tool related environment variables.
#
# Loaded *before* Oh My Zsh (see zsh/zshrc). Only interactive-shell settings
# belong here. PATH is composed with the zsh `path` array so that the
# `typeset -gU path` uniqueness set up in .zshrc is honoured and directories
# containing spaces keep working.

# docker / colima begin
export DOCKER_HOST="${DOCKER_HOST:-unix://${HOME}/.colima/default/docker.sock}"
# docker / colima end

# ollama begin
# Placeholder used by OpenAI-compatible clients connecting to local Ollama.
export OLLAMA_API_KEY="${OLLAMA_API_KEY:-ollama-local}"
# ollama end

# brew begin
export HOMEBREW_UPDATE_TO_TAG=1
export HOMEBREW_NO_ANALYTICS=1
export HOMEBREW_NO_INSECURE_REDIRECT=1
# Use a home-relative path so Homebrew can expand it without splitting spaces.
if [[ " ${HOMEBREW_CASK_OPTS:-} " != *" --appdir="* ]]; then
  export HOMEBREW_CASK_OPTS="--appdir=~/Applications${HOMEBREW_CASK_OPTS:+ $HOMEBREW_CASK_OPTS}"
fi
# brew end

# zoxide begin
export _ZO_FZF_OPTS="--height 40% --layout=reverse --border"
export _ZO_EXCLUDE_DIRS="$HOME:$HOME/Downloads"
# zoxide end

# rust begin
# rustup installs into ~/.cargo/bin; only prepend it when it exists.
if [[ -d "$HOME/.cargo/bin" ]]; then
  path=("$HOME/.cargo/bin" $path)
fi
# rust end

# jdk begin
# The keg is intentionally not linked by Homebrew.
if [[ -n ${HOMEBREW_PREFIX:-} && -d "$HOMEBREW_PREFIX/opt/openjdk@17/bin" ]]; then
  path=("$HOMEBREW_PREFIX/opt/openjdk@17/bin" $path)
fi
# jdk end

# maven begin
# apache-maven-* is unpacked by hand under ~/Developer/tools, so resolve the
# newest installation instead of hard-coding a version that will go stale.
typeset -a _maven_dirs=("$HOME/Developer/tools"/apache-maven-*(Nom[1]))

if (( ${#_maven_dirs[@]} > 0 )); then
  export MAVEN_HOME="${_maven_dirs[-1]}"
  if [[ -d "$MAVEN_HOME/bin" ]]; then
    path=("$MAVEN_HOME/bin" $path)
  fi
fi

unset _maven_dirs
# maven end
