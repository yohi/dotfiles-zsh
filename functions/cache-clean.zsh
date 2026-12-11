# Interactive, allowlist-only cleanup of $HOME/.cache (Linux/GNU tools).
function cache-clean() {
    (
    emulate -L zsh
    setopt pipefail
    local dry_run=0 downloads=0 rc=0 arg root root_id entry browser profile kind
    local measurement kib identity current answer tool
    local -i total=0 reclaimed=0 i
    local -a candidates labels targets identities sizes
    for arg in "$@"; do
        case "$arg" in
            --dry-run) dry_run=1 ;;
            --downloads) downloads=1 ;;
            -h|--help)
                print -r -- 'Usage: cache-clean [--dry-run] [--downloads]'
                print -r -- 'Lists exact paths, purposes and sizes; deletion always requires interactive confirmation.'
                print -r -- 'Close affected applications first. --downloads includes artifacts that must be downloaded again.'
                return 0 ;;
            *) print -u2 -r -- "Unknown option: $arg"; return 2 ;;
        esac
    done
    if [[ $OSTYPE != linux* || -z ${HOME:-} || $HOME != /* ]] || (( EUID == 0 )); then
        print -u2 -r -- 'Requires Linux and a non-root user with an absolute HOME.'
        return 1
    fi
    root="${HOME:A}/.cache"
    if [[ ! -e "$root" && ! -L "$root" ]]; then
        print -r -- 'No cache directory found.'; return 0
    fi
    if [[ ! -d "$root" || -L "$root" || ${root:A} != "$root" || ! -O "$root" ]]; then
        print -u2 -r -- 'Unsafe cache root.'; return 1
    fi
    for tool in du stat rm; do
        if ! whence -p "$tool" >/dev/null; then
            print -u2 -r -- "Missing dependency: $tool"; return 1
        fi
    done
    root_id=$(command stat -c '%d:%i:%u' -- "$root") || return 1

    # Helpers are scoped to this subshell. Reject nested mounts, including bind mounts
    # on the same filesystem. Linux mountinfo escapes whitespace and backslashes.
    function _cache_clean_safe() {
        local p=$1 info record mp
        local -a parts
        [[ -d "$root" && ! -L "$root" && ${root:A} == "$root" && -O "$root" ]] || return 1
        [[ $(command stat -c '%d:%i:%u' -- "$root") == "$root_id" ]] || return 1
        [[ "$p" == "$root/"* && -d "$p" && ! -L "$p" && ${p:A} == "$p" && -O "$p" ]] || return 1
        info=$(< /proc/self/mountinfo) || return 1
        [[ -n "$info" ]] || return 1
        for record in "${(@f)info}"; do
            parts=( ${(s: :)record} )
            (( ${#parts} >= 6 )) || return 1
            mp=$(printf '%b.' "${parts[5]}") || return 1
            mp=${mp%.}
            if [[ "$mp" == "$root" || "$mp" == "$p" || "$mp" == "$p/"* ||
                  ( "$mp" == "$root/"* && "$p" == "$mp/"* ) ]]; then
                return 1
            fi
        done
        return 0
    }
    function _cache_clean_add() {
        candidates+=("$root/$1")
        labels+=("$2")
    }
    _cache_clean_add thumbnails 'Desktop image thumbnails'
    _cache_clean_add fontconfig 'Fontconfig font index'
    _cache_clean_add mesa_shader_cache 'Mesa GPU shader cache'
    _cache_clean_add mesa_shader_cache_db 'Mesa GPU shader cache database'
    _cache_clean_add go-build 'Go compiled build artifacts'
    _cache_clean_add pip 'Python pip package cache'
    _cache_clean_add black 'Black formatter cache'
    _cache_clean_add YAPF 'YAPF formatter cache'
    _cache_clean_add biome 'Biome tool cache'
    _cache_clean_add matplotlib 'Matplotlib cache'
    _cache_clean_add jedi 'Jedi completion cache'
    _cache_clean_add gnome-software 'GNOME Software cache'
    _cache_clean_add cursor-compile-cache 'Cursor compiled code cache'
    _cache_clean_add qtshadercache-x86_64-little_endian-lp64 'Qt GPU shader cache'

    # Only known browser cache directories; never remove a whole profile.
    local -A browser_names=(
        google-chrome 'Google Chrome'
        google-chrome-beta 'Google Chrome Beta'
        google-chrome-unstable 'Google Chrome Dev'
        BraveSoftware/Brave-Browser 'Brave'
        microsoft-edge 'Microsoft Edge'
        vivaldi 'Vivaldi'
        net.imput.helium 'Helium'
    )
    local browser_path
    for browser in ${(ok)browser_names}; do
        browser_path="$root/$browser"
        [[ -d "$root/$browser" && ${browser_path:A} == "$root/$browser" ]] || continue
        for kind in ShaderCache GrShaderCache GraphiteDawnCache; do
            _cache_clean_add "$browser/$kind" "${browser_names[$browser]}: $kind"
        done
        for profile in "$root/$browser"/*(N/); do
            case "${profile:t}" in
                Default|Profile\ *|Guest\ Profile|System\ Profile)
                    for kind in Cache 'Code Cache' GPUCache; do
                        _cache_clean_add "$browser/${profile:t}/$kind" "${browser_names[$browser]}: ${profile:t} / $kind"
                    done ;;
            esac
        done
    done
    if (( downloads )); then
        _cache_clean_add Homebrew/downloads 'Homebrew downloads (re-download required)'
        _cache_clean_add node-gyp 'Node.js build headers (re-download required)'
        _cache_clean_add electron 'Electron downloads (re-download required)'
        _cache_clean_add electron-builder 'Electron Builder downloads (re-download required)'
    fi

    printf 'Cache root: %s\n' "${(q)root}" || return 1
    if (( dry_run )); then print -r -- 'Mode: DRY-RUN' || return 1
    else print -r -- 'Mode: INTERACTIVE CLEANUP' || return 1; fi
    print -r -- 'Deletion candidates (allocated KiB):' || return 1
    for (( i=1; i<=${#candidates}; ++i )); do
        entry=${candidates[i]}
        [[ -e "$entry" || -L "$entry" ]] || continue
        if ! _cache_clean_safe "$entry"; then
            print -u2 -r -- "[SKIP] Unsafe target: ${(q)entry}"; rc=1; continue
        fi
        identity=$(command stat -c '%d:%i:%f:%u:%y:%z' -- "$entry") || { rc=1; continue; }
        if ! measurement=$(command du -skx -- "$entry"); then
            print -u2 -r -- "[SKIP] Cannot measure: ${(q)entry}"; rc=1; continue
        fi
        kib=${measurement%%$'\t'*}
        if [[ "$kib" != <-> ]]; then
            print -u2 -r -- "[SKIP] Invalid measurement: ${(q)entry}"; rc=1; continue
        fi
        printf '  %s\n    Path: %s\n    Size: %s KiB\n' "${(V)labels[i]}" "${(q)entry}" "$kib" || return 1
        targets+=("$entry"); identities+=("$identity"); sizes+=("$kib")
        (( total += kib ))
    done
    printf '\nTotal candidate usage: %s KiB (%s targets)\n' "$total" "${#targets}" || return 1
    print -r -- 'Protected: AI runtimes/auth, OpenCode, Codex, APM, browser profiles, models, validation data and all unlisted paths.' || return 1
    print -r -- 'Close affected applications before deleting. Caches will be regenerated; downloads may be needed.' || return 1
    (( ${#targets} > 0 )) || return "$rc"
    if (( dry_run )); then print -r -- 'No files deleted.'; return "$rc"; fi
    if [[ ! -t 0 || ! -t 1 ]]; then
        print -u2 -r -- 'Deletion requires interactive terminal input and output.'; return 1
    fi
    printf 'Delete ONLY the listed paths? [y/N]: ' || return 1
    if ! IFS= read -r answer || [[ "$answer" != [yY] ]]; then
        print -r -- 'Cancelled. No files deleted.'; return "$rc"
    fi

    for (( i=1; i<=${#targets}; ++i )); do
        entry=${targets[i]}
        if ! _cache_clean_safe "$entry" ||
           ! current=$(command stat -c '%d:%i:%f:%u:%y:%z' -- "$entry") ||
           [[ "$current" != "${identities[i]}" ]]; then
            print -u2 -r -- "[SKIP] Target changed: ${(q)entry}"; rc=1; continue
        fi
        if ! measurement=$(command du -skx -- "$entry") || [[ ${measurement%%$'\t'*} != "${sizes[i]}" ]]; then
            print -u2 -r -- "[SKIP] Target size changed or unreadable: ${(q)entry}"; rc=1; continue
        fi
        if ! _cache_clean_safe "$entry" ||
           ! current=$(command stat -c '%d:%i:%f:%u:%y:%z' -- "$entry") ||
           [[ "$current" != "${identities[i]}" ]]; then
            print -u2 -r -- "[SKIP] Target changed: ${(q)entry}"; rc=1; continue
        fi
        if command rm -rf --one-file-system -- "$entry" && [[ ! -e "$entry" && ! -L "$entry" ]]; then
            print -r -- "[OK] ${(q)entry}"
            (( reclaimed += sizes[i] ))
        else
            print -u2 -r -- "[FAIL] ${(q)entry}"; rc=1
        fi
    done
    printf 'Removed candidate usage (pre-delete estimate): %s KiB\n' "$reclaimed"
    return "$rc"
    )
}
