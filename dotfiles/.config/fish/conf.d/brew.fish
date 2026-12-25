# Homebrew configuration for fish shell (preserves system binary precedence)
if test -d /home/linuxbrew/.linuxbrew/bin
    if not set -q HOMEBREW_PREFIX; or test -z "$HOMEBREW_PREFIX"
        set -gx HOMEBREW_PREFIX /home/linuxbrew/.linuxbrew
        set -gx HOMEBREW_CELLAR /home/linuxbrew/.linuxbrew/Cellar
        set -gx HOMEBREW_REPOSITORY /home/linuxbrew/.linuxbrew/Homebrew
        set -gx INFOPATH "/home/linuxbrew/.linuxbrew/share/info:$INFOPATH"
    end
    for d in /home/linuxbrew/.linuxbrew/bin /home/linuxbrew/.linuxbrew/sbin
        if set -l idx (contains -i -- $d $fish_user_paths)
            set -e fish_user_paths[$idx]
        end
    end
    fish_add_path --path --append --move /home/linuxbrew/.linuxbrew/bin /home/linuxbrew/.linuxbrew/sbin
else if test -d /opt/homebrew/bin
    if not set -q HOMEBREW_PREFIX; or test -z "$HOMEBREW_PREFIX"
        set -gx HOMEBREW_PREFIX /opt/homebrew
        set -gx HOMEBREW_CELLAR /opt/homebrew/Cellar
        set -gx HOMEBREW_REPOSITORY /opt/homebrew
        set -gx INFOPATH "/opt/homebrew/share/info:$INFOPATH"
    end
    for d in /opt/homebrew/bin /opt/homebrew/sbin
        if set -l idx (contains -i -- $d $fish_user_paths)
            set -e fish_user_paths[$idx]
        end
    end
    fish_add_path --path --append --move /opt/homebrew/bin /opt/homebrew/sbin
end
