# 1) Ensure user-local binaries are in PATH
fish_add_path $HOME/.local/bin

# --- CUDA Toolkit (guarded) ---
if test -d /usr/local/cuda-12.9/bin
    fish_add_path /usr/local/cuda-12.9/bin
end
if test -d /usr/local/cuda-12.9/lib64
    set -gx LD_LIBRARY_PATH /usr/local/cuda-12.9/lib64 $LD_LIBRARY_PATH
end

if command -q mise
    mise activate fish | source
end

# Initialize starship if it's installed (version-independent)
if command -q starship
    starship init fish | source
end

# 2) Only in interactive sessions…
if status is-interactive
    # Initialize atuin if it's installed
    if command -q atuin
        atuin init fish | source
    end

    set -Ux EGET_BIN $HOME/.local/bin
    if not contains $EGET_BIN $fish_user_paths
        set -Ux fish_user_paths $EGET_BIN $fish_user_paths
    end

    # Ensure XDG_CONFIG_HOME falls back to ~/.config
    set -l config_home $XDG_CONFIG_HOME
    if test -z "$config_home"
        set config_home $HOME/.config
    end

    # Export AQUA_GLOBAL_CONFIG (use existing value or empty, then append the default path)
    set -gx AQUA_GLOBAL_CONFIG "$AQUA_GLOBAL_CONFIG:$config_home/aquaproj-aqua/aqua.yaml"

    if command -q zoxide
        zoxide init fish | source
    end
end

# add ~/.pixi/bin to your PATH if it exists
if test -d $HOME/.pixi/bin
    fish_add_path $HOME/.pixi/bin
end

# add /opt/nanobrew/prefix/bin to your PATH if it exists
if test -d /opt/nanobrew/prefix/bin
    fish_add_path /opt/nanobrew/prefix/bin
end

# add /opt/ubrew/prefix/bin to your PATH if it exists (after system binaries)
if test -d /opt/ubrew/prefix/bin
    if set -l idx (contains -i -- /opt/ubrew/prefix/bin $fish_user_paths)
        set -e fish_user_paths[$idx]
    end
    fish_add_path --path --append --move /opt/ubrew/prefix/bin
end

# Initialize pixi completion if it's installed
if command -q pixi
    pixi completion --shell fish | source
end

# --- Homebrew Performance Optimizations ---
if test -d /home/linuxbrew/.linuxbrew
    set -gx HOMEBREW_NO_ANALYTICS 1
    set -gx HOMEBREW_NO_AUTO_UPDATE 1
    set -gx HOMEBREW_NO_INSTALL_CLEANUP TRUE
    set -gx HOMEBREW_DEVELOPER 1
    set -gx HOMEBREW_DOWNLOAD_CONCURRENCY 16
    set -gx HOMEBREW_PREFIX /home/linuxbrew/.linuxbrew
    set -gx HOMEBREW_CELLAR /home/linuxbrew/.linuxbrew/Cellar

    for d in $HOMEBREW_PREFIX/bin $HOMEBREW_PREFIX/sbin
        if set -l idx (contains -i -- $d $fish_user_paths)
            set -e fish_user_paths[$idx]
        end
        if test -d $d
            fish_add_path --path --append --move $d
        end
    end
end

# Deduplicate PATH while keeping non-empty entries in first-seen order
set -l unique_paths
for path_item in $PATH
    if test -n "$path_item"; and not contains -- "$path_item" $unique_paths
        set unique_paths $unique_paths $path_item
    end
end
set -gx PATH $unique_paths

# Fallback GITHUB_TOKEN lookup after PATH, Mise activation, and Homebrew setup
if not set -q GITHUB_TOKEN; or test -z "$GITHUB_TOKEN"
    if test -f "$__fish_config_dir/conf.d/github-token.fish"
        source "$__fish_config_dir/conf.d/github-token.fish"
    end
end

# 9Router gateway
set -gx NINEROUTER_URL "http://localhost:20128"

# Load encrypted API keys via fnox when age identity is available
if command -q fnox; and test -f "$HOME/.config/fnox/config.toml"; and begin test -f "$HOME/.config/fnox/age.txt"; or test -n "$FNOX_AGE_KEY"; or test -n "$FNOX_AGE_KEY_FILE"; end
    set -l _fnox_age_file "$HOME/.config/fnox/age.txt"
    if test -n "$FNOX_AGE_KEY_FILE"
        set _fnox_age_file "$FNOX_AGE_KEY_FILE"
    end
    for _key in ARTIFICIAL_ANALYSIS_API_KEY NINEROUTER_KEY
        set -l _val ""
        if test -z "$FNOX_AGE_KEY"
            set _val (env -u FNOX_AGE_KEY FNOX_AGE_KEY_FILE="$_fnox_age_file" fnox -c "$HOME/.config/fnox/config.toml" get --if-missing ignore $_key 2>/dev/null)
        else
            set _val (fnox -c "$HOME/.config/fnox/config.toml" get --if-missing ignore $_key 2>/dev/null)
        end
        if test -n "$_val"
            set -gx $_key "$_val"
        end
    end
end

# Bluefin CLI shell experience
if status is-interactive; and type -q bluefin-cli
    bluefin-cli init fish | source # bluefin-cli shell-config
end

# Aube shims (npm, npx, pnpm, pnpx, yarn, yarnpkg) & global bin
if test -d "$HOME/.local/share/aube/bin"
    fish_add_path --path --append "$HOME/.local/share/aube/bin"
end
if test -d "$HOME/.local/share/aube/shims"
    fish_add_path --prepend --move "$HOME/.local/share/aube/shims"
end

# Blood CLI shims (rg, fd, du, jq, awk) — first on PATH
if test -d "$HOME/.blood/shims"
    fish_add_path --prepend --move "$HOME/.blood/shims"
end
