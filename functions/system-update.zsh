# Update Ubuntu/Debian packages and Homebrew from a single command.
function system-update() {
    emulate -L zsh

    if (( $# != 0 )); then
        print -u2 -r -- 'Usage: system-update'
        return 2
    fi

    if [[ $OSTYPE != linux* ]] || ! whence -p apt >/dev/null || ! whence -p sudo >/dev/null; then
        print -u2 -r -- 'system-update requires Linux, apt and sudo.'
        return 1
    fi
    if (( EUID == 0 )); then
        print -u2 -r -- 'Run as a regular user, not root.'
        return 1
    fi

    print -r -- '=== APT: update / upgrade / dist-upgrade / autoremove ==='
    print -r -- 'Warning: dist-upgrade and autoremove may remove packages (-y).'
    command sudo apt update &&
        command sudo apt upgrade -y &&
        command sudo apt dist-upgrade -y &&
        command sudo apt autoremove -y || return $?

    if whence -p brew >/dev/null; then
        print -r -- '=== Homebrew: update / upgrade ==='
        command brew update &&
            command brew upgrade || return $?
    else
        print -r -- 'Homebrew not installed; skipping.'
    fi

    print -r -- 'System update completed.'
}
