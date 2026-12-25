# Interactive CLI helpers and on-demand vendor autoload refresh.

def --wrapped cat [...files: path]: [nothing -> string, any -> string] {
    if ($files | is-empty) {
        $in | to text
    } else {
        $files | each {|file| open --raw $file | to text } | str join ""
    }
}

def --wrapped b [...args: string]: any -> any {
    if (which bat | is-not-empty) {
        bat --paging=auto ...$args
    } else {
        try { open ...$args }
    }
}

def --env fcd []: nothing -> nothing {
    if (which fd | is-not-empty) and (which fzf | is-not-empty) {
        let res = (try { fd --type d --hidden --exclude .git | fzf --preview 'tree -C -L 2 {}' | str trim })
        if ($res != null) and ($res | is-not-empty) {
            try { cd $res }
        }
    }
}

def gst []: nothing -> table {
    if (which git | is-not-empty) {
        git status --short | lines | where { is-not-empty } | parse --regex '^(?<status>.{2}) (?<file>.*)$'
    } else { [] }
}

def sha256 [...files: path]: nothing -> table {
    $files | each {|file| {hash: (open --raw $file | hash sha256), file: $file} }
}

def md5 [...files: path]: nothing -> table {
    $files | each {|file| {hash: (open --raw $file | hash md5), file: $file} }
}

# Regenerate vendor autoload scripts on demand (pass --mise to also refresh mise.nu).
def refresh-autoloads [--mise]: nothing -> nothing {
    let dir = ($nu.data-dir | path join vendor autoload)
    try {
        mkdir $dir
        if $mise and (which mise | is-not-empty) {
            mise activate nu | save --force ($dir | path join mise.nu)
        }
        if (which atuin | is-not-empty) {
            atuin init nu | save --force ($dir | path join atuin.nu)
        }
        if (which starship | is-not-empty) {
            starship init nu | save --force ($dir | path join starship.nu)
        }
        if (which zoxide | is-not-empty) {
            zoxide init nushell | save --force ($dir | path join zoxide.nu)
        }
        if (which carapace | is-not-empty) {
            with-env {CARAPACE_BRIDGES: "zsh,fish,bash,inshellisense"} {
                carapace _carapace nushell | save --force ($dir | path join carapace.nu)
            }
        }
    }
}
