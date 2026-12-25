# Zoxide tab completion (frecency-ranked directories + local subdirectories)
# Loaded from user autoload dir after vendor/autoload/zoxide.nu so custom z/zi
# wrappers override zoxide's plain aliases without double-sourcing zoxide.nu.
def nu-complete-zoxide [place: record]: nothing -> record {
    let query = ($place.command | skip 1 | where { is-not-empty })
    let zoxide_dirs = (
        try {
            zoxide query --list --exclude $env.PWD -- ...$query | lines
        } catch {
            []
        }
    )
    let local_dirs = (
        try {
            ls | where type == dir | get name
        } catch {
            []
        }
    )
    {
        options: {
            sort: false
            completion_algorithm: fuzzy
            case_sensitive: false
        }
        completions: ($zoxide_dirs | append $local_dirs | uniq)
    }
}

def --env --wrapped z [...rest: string@nu-complete-zoxide]: nothing -> nothing {
    __zoxide_z ...$rest
}

def --env --wrapped zi [...rest: string@nu-complete-zoxide]: nothing -> nothing {
    __zoxide_zi ...$rest
}
