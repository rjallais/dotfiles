#!/usr/bin/env nu
# Generate Nushell vendor/autoload integration scripts safely.

let autoload_dir = ($nu.data-dir | path join "vendor" "autoload")
mkdir $autoload_dir

def write-atomic [target: path, content: string] {
    let tmp = $"($target).tmp.($nu.pid)"
    $content | save --force $tmp
    mv --force $tmp $target
}

def render-init [
    name: string
    bin_name: string
    mise_spec: string
    cmd_args: list<string>
    target: path
] {
    let resolved = (
        which $bin_name
        | get -o 0.path
        | default (
            ["/home/linuxbrew/.linuxbrew/bin" "/opt/homebrew/bin"]
            | each {|d| $d | path join $bin_name }
            | where {|p| $p | path exists }
            | get -o 0
        )
    )
    let resolved_out = if $resolved != null {
        try { ^$resolved ...$cmd_args | complete } catch {|err| { exit_code: 1, stdout: "", stderr: $err.msg } }
    } else {
        { exit_code: 1, stdout: "", stderr: "tool unavailable" }
    }

    let out = if $resolved_out.exit_code == 0 and ($resolved_out.stdout | str trim | is-not-empty) {
        $resolved_out
    } else if (which mise | is-not-empty) {
        ^mise exec $mise_spec -- $bin_name ...$cmd_args | complete
    } else {
        $resolved_out
    }

    if $out.exit_code == 0 and ($out.stdout | str trim | is-not-empty) {
        write-atomic $target $out.stdout
        return true
    }

    let detail = ($out.stderr | default "" | str trim)
    print -e $"Warning: failed to generate ($name) autoload; keeping any existing ($target). ($detail)"
    false
}

print "Generating Nushell autoload scripts..."

let mise_out = if (which mise | is-not-empty) {
    ^mise activate nu | complete
} else {
    { exit_code: 1, stdout: "", stderr: "mise not found" }
}
if $mise_out.exit_code == 0 and ($mise_out.stdout | str trim | is-not-empty) {
    write-atomic ($autoload_dir | path join "mise.nu") $mise_out.stdout
} else {
    let detail = ($mise_out.stderr | default "" | str trim)
    print -e $"Error: failed to generate required mise autoload; keeping any existing mise.nu. ($detail)"
    exit 1
}

render-init "starship" "starship" "starship" ["init" "nu"] ($autoload_dir | path join "starship.nu") | ignore
render-init "zoxide" "zoxide" "zoxide" ["init" "nushell"] ($autoload_dir | path join "zoxide.nu") | ignore
render-init "atuin" "atuin" "atuin" ["init" "nu"] ($autoload_dir | path join "atuin.nu") | ignore
render-init "carapace" "carapace" "carapace" ["_carapace" "nushell"] ($autoload_dir | path join "carapace.nu") | ignore

let brew_target = ($autoload_dir | path join "brew.nu")
if ("/home/linuxbrew/.linuxbrew/bin" | path exists) {
    write-atomic $brew_target "# Homebrew PATH setup\nif '/home/linuxbrew/.linuxbrew/bin' not-in $env.PATH {\n    $env.PATH = ($env.PATH | append '/home/linuxbrew/.linuxbrew/bin' | append '/home/linuxbrew/.linuxbrew/sbin')\n}\n"
} else if ("/opt/homebrew/bin" | path exists) {
    write-atomic $brew_target "# Homebrew PATH setup\nif '/opt/homebrew/bin' not-in $env.PATH {\n    $env.PATH = ($env.PATH | append '/opt/homebrew/bin' | append '/opt/homebrew/sbin')\n}\n"
} else {
    write-atomic $brew_target "# Homebrew not present on this platform\n"
}

let plugin_config = ($nu.default-config-dir | path join "plugin.msgpackz")
let nu_bin_dir = ($nu.current-exe | path dirname)
let exe_ext = if $nu.os-info.name == "windows" { ".exe" } else { "" }
mkdir $nu.default-config-dir
for name in [formats gstat inc polars query] {
    let bin = ($nu_bin_dir | path join $"nu_plugin_($name)($exe_ext)")
    if ($bin | path exists) {
        try { plugin add --plugin-config $plugin_config $bin } catch {|err|
            print -e $"Warning: failed to register plugin ($name): ($err.msg)"
        }
    }
}

let bluefin_nu = ($nu.default-config-dir | path join "bluefin-cli.nu")
if $nu.os-info.name != "windows" and (not ($bluefin_nu | path exists)) and (which bluefin-cli | is-not-empty) {
    render-init "bluefin-cli" "bluefin-cli" "github:tuna-os/bluefin-cli" ["init" "nu"] $bluefin_nu | ignore
}

print "Nushell autoload scripts refreshed"
