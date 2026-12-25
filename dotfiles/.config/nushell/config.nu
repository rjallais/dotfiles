# All configuration (including env vars) lives here; env.nu is deprecated.
# Commands live in autoload/{helpers,sysexts,zoxide-completions}.nu.
# Field-level updates keep re-sourcing safe for autoloaded hooks/bindings.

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

let pre_mise_paths = (
    [
        ($nu.home-dir | path join .blood shims)
        /usr/bin
        ($nu.home-dir | path join .local share aube shims)
    ]
    | where { path exists }
)
let post_mise_paths = (
    [
        ($nu.home-dir | path join .local share mise shims)
        ($nu.home-dir | path join .local share aube bin)
        /home/linuxbrew/.linuxbrew/bin
        /home/linuxbrew/.linuxbrew/sbin
        /opt/ubrew/prefix/bin
        ($nu.home-dir | path join .local bin)
    ]
    | where { path exists }
)
$env.__nu_config = (
    $env.__nu_config?
    | default {}
    | upsert pre_mise_paths $pre_mise_paths
    | upsert post_mise_paths $post_mise_paths
)

def --env normalize-wsl-mise-paths []: nothing -> nothing {
    if $env.WSL_DISTRO_NAME? == null {
        return
    }
    $env.PATH = (
        $env.PATH
        | where {|p|
            (not ($p | str contains "/AppData/Local/mise/shims")) and (not ($p | str contains "/scoop/apps/mise/current/bin")) and (not ($p | str contains "/AppData/Local/mise/installs"))
        }
        | uniq
    )
}

def --env normalize-path []: nothing -> nothing {
    let pre = ($env.__nu_config?.pre_mise_paths? | default [])
    let post = ($env.__nu_config?.post_mise_paths? | default [])
    let installs = ($"($env.MISE_DATA_DIR? | default ($nu.home-dir | path join .local share mise) | path join installs)/")
    let mise_active = ($env.PATH | where {|x| $x | str starts-with $installs })
    let rest = ($env.PATH | where {|x| ($x not-in $pre) and ($x not-in $post) and ($x not-in $mise_active) })
    $env.PATH = [...$pre ...$mise_active ...$post ...$rest] | uniq
}
normalize-path

if $env.WSL_DISTRO_NAME? != null {
    normalize-wsl-mise-paths
    if $env.__nu_config?.wsl_mise_hook? != true {
        $env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt? | default [] | append {code: { normalize-wsl-mise-paths }})
        $env.__nu_config = ($env.__nu_config | upsert wsl_mise_hook true)
    }
}
if $env.__nu_config?.normalize_path_hook? != true {
    $env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt? | default [] | append {code: { normalize-path }})
    $env.__nu_config = ($env.__nu_config | upsert normalize_path_hook true)
}

if ("/home/linuxbrew/.linuxbrew" | path exists) {
    load-env {
        HOMEBREW_NO_ANALYTICS: 1
        HOMEBREW_NO_AUTO_UPDATE: 1
        HOMEBREW_NO_INSTALL_CLEANUP: TRUE
        HOMEBREW_DEVELOPER: 1
        HOMEBREW_DOWNLOAD_CONCURRENCY: 16
        HOMEBREW_PREFIX: /home/linuxbrew/.linuxbrew
        HOMEBREW_CELLAR: /home/linuxbrew/.linuxbrew/Cellar
    }
}

load-env {
    CARAPACE_BRIDGES: "zsh,fish,bash"
    CLAUDE_CODE_USE_VERTEX: 1
    CLOUD_ML_REGION: global
    ANTHROPIC_VERTEX_PROJECT_ID: gen-lang-client-0448119314
    GOOGLE_CLOUD_PROJECT: gen-lang-client-0448119314
    GOOGLE_CLOUD_LOCATION: global
    AQUA_GLOBAL_CONFIG: ($nu.home-dir | path join aqua.yaml)
    NINEROUTER_URL: "http://localhost:20128"
}

# Parse last valid non-empty OPENAI_API_KEY from ~/.hermes/.env without executing it
let hermes_env = ($nu.home-dir | path join .hermes .env)
if ($hermes_env | path exists) {
    let key = (
        try {
            open --raw $hermes_env
            | lines
            | each {|l|
                let m = ($l | parse --regex '^\s*(?:export\s+)?OPENAI_API_KEY\s*=\s*(.+?)\s*$')
                if ($m | is-not-empty) {
                    let raw = $m.0.capture0
                    if ($raw | str starts-with '"') {
                        let cap = ($raw | parse --regex '^"((?:[^"\\]|\\.)*)"\s*(?:#.*)?$' | get --optional 0.capture0)
                        if $cap != null {
                            try { $"\"($cap)\"" | from json } catch {
                                $cap | str replace --all '\"' '"' | str replace --all '\\' '\'
                            }
                        } else { null }
                    } else if ($raw | str starts-with "'") {
                        let cap = ($raw | parse --regex "^'((?:[^'\\\\]|\\\\.)*)'\\s*(?:#.*)?$" | get --optional 0.capture0)
                        if $cap != null {
                            $cap | str replace --all "\\'" "'" | str replace --all '\\' '\'
                        } else { null }
                    } else {
                        ($raw | str replace --regex '(?:^|\s+)#.*$' '' | str trim)
                    }
                } else { null }
            }
            | where {|v| ($v != null) and ($v | is-not-empty) }
            | reverse
            | get --optional 0
        } catch { null }
    )
    if ($key != null) and ($key | is-not-empty) {
        $env.OPENAI_API_KEY = $key
    }
}

# Load encrypted API keys via fnox when age identity is available
let fnox_cfg = ($nu.home-dir | path join .config fnox config.toml)
let fnox_age = ($nu.home-dir | path join .config fnox age.txt)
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
if ($env.BLUEFIN_SKIP_AUTOLOAD_REFRESH? == null) and ([atuin.nu starship.nu zoxide.nu carapace.nu] | all {|f| ($VENDOR_AUTOLOAD | path join $f | path exists) }) {
    $env.BLUEFIN_SKIP_AUTOLOAD_REFRESH = "1"
}

const BLUEFIN_CLI_PATH = ($nu.default-config-dir | path join bluefin-cli.nu)
const BLUEFIN_CLI = if ($BLUEFIN_CLI_PATH | path exists) { $BLUEFIN_CLI_PATH } else { null }
source $BLUEFIN_CLI # bluefin-cli shell-config
