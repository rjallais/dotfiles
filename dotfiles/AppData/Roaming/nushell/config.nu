# Windows Nushell configuration (env.nu merged; field-level overrides are re-source safe).

$env.config.show_banner = false
$env.config.table.index_mode = "auto"
$env.config.history.file_format = "sqlite"
$env.config.completions.algorithm = "fuzzy"
$env.config.footer_mode = "auto"
$env.config.cursor_shape.emacs = "line"
$env.config.cursor_shape.vi_insert = "line"
$env.config.cursor_shape.vi_normal = "block"

$env.config.menus = (
    $env.config.menus
    | where name != completion_menu
    | append {
        name: completion_menu
        only_buffer_difference: false
        marker: "| "
        type: {
            layout: ide
            min_completion_width: 0
            max_completion_width: 50
            max_completion_height: 10
            padding: 0
            cursor_offset: 0
            description_mode: prefer_right
            min_description_width: 0
            max_description_width: 50
            max_description_height: 10
            description_offset: 1
            correct_cursor_pos: false
        }
        style: {
            text: "#cdd6f4"
            selected_text: {attr: r}
            description_text: "#9399b2"
            match_text: {attr: u}
            selected_match_text: {attr: ur}
        }
    }
)

let custom_kb_names = [accept_ghost_text accept_ghost_word accept_ghost_word_alt history_up]
let has_atuin_up = ($env.config.keybindings | any {|kb| $kb.name? == atuin_up_arrow })
let ghost_kb = [
    {
        name: accept_ghost_text
        modifier: none
        keycode: right
        mode: [emacs vi_normal vi_insert]
        event: {until: [{send: HistoryHintComplete} {send: MenuRight} {send: Right}]}
    }
    {
        name: accept_ghost_word
        modifier: control
        keycode: right
        mode: [emacs vi_normal vi_insert]
        event: {until: [{send: HistoryHintWordComplete} {edit: MoveWordRight}]}
    }
    {
        name: accept_ghost_word_alt
        modifier: alt
        keycode: right
        mode: [emacs vi_normal vi_insert]
        event: {until: [{send: HistoryHintWordComplete} {edit: MoveWordRight}]}
    }
]
let fallback_up_kb = if $has_atuin_up { [] } else {
    [{
        name: history_up
        modifier: none
        keycode: up
        mode: [emacs vi_normal vi_insert]
        event: {until: [{send: MenuUp} {send: menu name: history_menu} {send: up}]}
    }]
}
$env.config.keybindings = [
    ...($env.config.keybindings | where {|kb| $kb.name? not-in $custom_kb_names })
    ...$ghost_kb
    ...$fallback_up_kb
]

let home = (
    [$env.HOME? $env.USERPROFILE? ($nu.home-dir? | default $nu.home-path?)]
    | where {|p| ($p != null) and (($p | str trim) | is-not-empty) }
    | get --optional 0
)
if $home != null {
    let front_bins = (
        [
            ($home | path join .local share aube shims)
            ($home | path join .local share mise shims)
            ($home | path join AppData Local mise shims)
            ($home | path join .local share aube bin)
            ($home | path join .local bin)
        ]
        | where { path exists }
    )
    if ($front_bins | is-not-empty) {
        $env.PATH = [...$front_bins ...($env.PATH | where {|x| $x not-in $front_bins })] | uniq
    }

    let fnox_cfg = ($home | path join .config fnox config.toml)
    let fnox_age = ($home | path join .config fnox age.txt)
    let has_age_key = (($env.FNOX_AGE_KEY? | default "" | str trim) | is-not-empty)
    let has_age_key_file = (($env.FNOX_AGE_KEY_FILE? | default "" | str trim) | is-not-empty)
    if (which fnox | is-not-empty) and ($fnox_cfg | path exists) and (($fnox_age | path exists) or $has_age_key or $has_age_key_file) {
        let fnox_env = if (not $has_age_key) and (not $has_age_key_file) and ($fnox_age | path exists) {
            {FNOX_AGE_KEY: null FNOX_AGE_KEY_FILE: $fnox_age}
        } else if (not $has_age_key) and $has_age_key_file {
            {FNOX_AGE_KEY: null}
        } else if $has_age_key and (not $has_age_key_file) {
            {FNOX_AGE_KEY_FILE: null}
        } else { {} }
        let res = (with-env $fnox_env { fnox -c $fnox_cfg export -f json --if-missing ignore ARTIFICIAL_ANALYSIS_API_KEY NINEROUTER_KEY | complete })
        if $res.exit_code == 0 and ($res.stdout | str trim | is-not-empty) {
            let parsed = (try { $res.stdout | from json } catch { {} })
            let secrets = ($parsed.secrets? | default {})
            if ($secrets | describe | str starts-with record) and ($secrets | is-not-empty) {
                load-env $secrets
            }
        }
    }
}

load-env {
    NINEROUTER_URL: "http://localhost:20128"
    CLAUDE_CODE_USE_VERTEX: 1
    CLOUD_ML_REGION: global
    ANTHROPIC_VERTEX_PROJECT_ID: gen-lang-client-0448119314
    GOOGLE_CLOUD_PROJECT: gen-lang-client-0448119314
    GOOGLE_CLOUD_LOCATION: global
}

const VENDOR_AUTOLOAD = ($nu.data-dir | path join vendor autoload)
const MISE_INIT = ($VENDOR_AUTOLOAD | path join mise.nu)
if (not ($MISE_INIT | path exists)) and (which mise | is-not-empty) {
    try {
        let out = (mise activate nu | complete)
        if $out.exit_code == 0 and ($out.stdout | str trim | is-not-empty) {
            mkdir $VENDOR_AUTOLOAD
            let tmp = $"($MISE_INIT).tmp.($nu.pid)"
            $out.stdout | save --force $tmp
            mv --force $tmp $MISE_INIT
        }
    }
}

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
