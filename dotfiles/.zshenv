# ~/.zshenv - Zsh environment setup for all shells

if [ -f "$HOME/.cargo/env" ]; then
    . "$HOME/.cargo/env"
fi

# Homebrew (Linuxbrew / macOS) — POSIX-safe, idempotent, preserves system binary precedence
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
