# ~/.bashrc - Bash configuration

# If not running interactively, don't do anything
[[ $- != *i* ]] && return

# History settings
HISTSIZE=10000
HISTFILESIZE=20000
HISTCONTROL=ignoreboth
shopt -s histappend

# Check window size after each command
shopt -s checkwinsize

# Enable color support
if [ -x /usr/bin/dircolors ]; then
    test -r ~/.dircolors && eval "$(dircolors -b ~/.dircolors)" || eval "$(dircolors -b)"
    alias ls='ls --color=auto'
    alias grep='grep --color=auto'
fi

# Common aliases
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'

# Git aliases
alias gs='git status'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gl='git log --oneline --graph'
alias gd='git diff'

# Prompt
PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '

# User local binaries
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# Load mise
if command -v mise &> /dev/null; then
    export SHELL_TYPE=bash
    eval "$(mise activate bash)"
fi

# Add mise shims to PATH (idempotent)
_mise_shims_dir="$HOME/.local/share/mise/shims"
case ":$PATH:" in
  *":$_mise_shims_dir:"*) :;;
  *)
    if [ -d "$_mise_shims_dir" ]; then
      export PATH="$_mise_shims_dir:$PATH"
    fi
    ;;
esac

# Load Rust environment only when installed.
if [ -f "$HOME/.cargo/env" ]; then
  . "$HOME/.cargo/env"
fi

# nanobrew (guarded — only if mounted/present)
if [ -d "/opt/nanobrew/prefix/bin" ]; then
  case ":$PATH:" in
    *":/opt/nanobrew/prefix/bin:"*) ;;
    *) export PATH="/opt/nanobrew/prefix/bin:$PATH" ;;
  esac
fi

# Homebrew (Linuxbrew / macOS) — preserves system binary precedence
if [ -d "/home/linuxbrew/.linuxbrew/bin" ]; then
    if [ -z "${HOMEBREW_PREFIX:-}" ]; then
        export HOMEBREW_PREFIX="/home/linuxbrew/.linuxbrew"
        export HOMEBREW_CELLAR="/home/linuxbrew/.linuxbrew/Cellar"
        export HOMEBREW_REPOSITORY="/home/linuxbrew/.linuxbrew/Homebrew"
        export INFOPATH="/home/linuxbrew/.linuxbrew/share/info:${INFOPATH:-}"
    fi
    case ":$PATH:" in
        *":/home/linuxbrew/.linuxbrew/bin:"*) ;;
        *) export PATH="$PATH:/home/linuxbrew/.linuxbrew/bin" ;;
    esac
    case ":$PATH:" in
        *":/home/linuxbrew/.linuxbrew/sbin:"*) ;;
        *) export PATH="$PATH:/home/linuxbrew/.linuxbrew/sbin" ;;
    esac
elif [ -d "/opt/homebrew/bin" ]; then
    if [ -z "${HOMEBREW_PREFIX:-}" ]; then
        export HOMEBREW_PREFIX="/opt/homebrew"
        export HOMEBREW_CELLAR="/opt/homebrew/Cellar"
        export HOMEBREW_REPOSITORY="/opt/homebrew"
        export INFOPATH="/opt/homebrew/share/info:${INFOPATH:-}"
    fi
    case ":$PATH:" in
        *":/opt/homebrew/bin:"*) ;;
        *) export PATH="$PATH:/opt/homebrew/bin" ;;
    esac
    case ":$PATH:" in
        *":/opt/homebrew/sbin:"*) ;;
        *) export PATH="$PATH:/opt/homebrew/sbin" ;;
    esac
fi

# ubrew (guarded — after Homebrew)
_ubrew_bin_dir="/opt/ubrew/prefix/bin"
case ":$PATH:" in
  *":$_ubrew_bin_dir:"*) :;;
  *)
    if [ -d "$_ubrew_bin_dir" ]; then
      export PATH="$PATH:$_ubrew_bin_dir"
    fi
    ;;
esac

# Bluefin CLI shell experience
if command -v bluefin-cli &> /dev/null; then
    eval "$(bluefin-cli init bash)" # bluefin-cli shell-config
elif command -v starship &> /dev/null; then
    eval "$(starship init bash)"
fi

# DigitalOcean Inference API key (for Grok CLI custom DO models)
# Parse last valid non-empty OPENAI_API_KEY from ~/.hermes/.env without executing it (mirrors Nushell config.nu)
if [ -f "$HOME/.hermes/.env" ]; then
    _openai_key=""
    _re_assign='^[[:space:]]*(export[[:space:]]+)?OPENAI_API_KEY[[:space:]]*=[[:space:]]*(.+)$'
    _re_dq='^"(([^"\\]|\\.)*)"[[:space:]]*(#.*)?$'
    _re_sq="^'(([^'\\\\]|\\\\.)*)'[[:space:]]*(#.*)?$"
    while IFS= read -r _line || [ -n "$_line" ]; do
        _line="${_line%$'\r'}"
        if [[ "$_line" =~ $_re_assign ]]; then
            _raw="${BASH_REMATCH[2]}"
            _raw="${_raw%"${_raw##*[![:space:]]}"}"
            _val=""
            if [[ "$_raw" == \"* ]]; then
                if [[ "$_raw" =~ $_re_dq ]]; then
                    _val="${BASH_REMATCH[1]}"
                    _val="${_val//\\\"/\"}"
                    _val="${_val//\\\\/\\}"
                fi
            elif [[ "$_raw" == \'* ]]; then
                if [[ "$_raw" =~ $_re_sq ]]; then
                    _val="${BASH_REMATCH[1]}"
                    _val="${_val//\\\'/\'}"
                    _val="${_val//\\\\/\\}"
                fi
            else
                _val="$(printf '%s\n' "$_raw" | sed -E 's/(^|[[:space:]]+)#.*$//')"
                _val="${_val%"${_val##*[![:space:]]}"}"
            fi
            if [ -n "$_val" ]; then
                _openai_key="$_val"
            fi
        fi
    done < "$HOME/.hermes/.env"
    if [ -n "$_openai_key" ]; then
        export OPENAI_API_KEY="$_openai_key"
    fi
    unset _openai_key _re_assign _re_dq _re_sq _line _raw _val
fi

# 9Router gateway
export NINEROUTER_URL="http://localhost:20128"

# Load encrypted API keys via fnox when age identity is available
if command -v fnox &> /dev/null && [ -f "$HOME/.config/fnox/config.toml" ] && { [ -f "$HOME/.config/fnox/age.txt" ] || [ -n "${FNOX_AGE_KEY:-}" ] || [ -n "${FNOX_AGE_KEY_FILE:-}" ]; }; then
    if [ -z "${FNOX_AGE_KEY:-}" ]; then
        eval "$(env -u FNOX_AGE_KEY FNOX_AGE_KEY_FILE="${FNOX_AGE_KEY_FILE:-$HOME/.config/fnox/age.txt}" fnox -c "$HOME/.config/fnox/config.toml" export -f shell --if-missing ignore ARTIFICIAL_ANALYSIS_API_KEY NINEROUTER_KEY 2>/dev/null || true)"
    else
        eval "$(fnox -c "$HOME/.config/fnox/config.toml" export -f shell --if-missing ignore ARTIFICIAL_ANALYSIS_API_KEY NINEROUTER_KEY 2>/dev/null || true)"
    fi
fi

# Aube shims (npm, npx, pnpm, pnpx, yarn, yarnpkg) & global bin
if [ -d "$HOME/.local/share/aube/bin" ]; then
    case ":$PATH:" in
        *":$HOME/.local/share/aube/bin:"*) ;;
        *) export PATH="$PATH:$HOME/.local/share/aube/bin" ;;
    esac
fi
if [ -d "$HOME/.local/share/aube/shims" ]; then
    case ":$PATH:" in
        *":$HOME/.local/share/aube/shims:"*) ;;
        *) export PATH="$HOME/.local/share/aube/shims:$PATH" ;;
    esac
fi

# Blood CLI shims (rg, fd, du, jq, awk) — first on PATH
if [ -d "$HOME/.blood/shims" ]; then
    case ":$PATH:" in
        *":$HOME/.blood/shims:"*) ;;
        *) export PATH="$HOME/.blood/shims:$PATH" ;;
    esac
fi

# Modern CLI tool aliases (checked after PATH setup so non-login shells see mise/brew/blood)
if command -v bat &> /dev/null; then
    alias cat='bat'
fi

if command -v rg &> /dev/null; then
    alias grep='rg'
fi
