# Source this from the observed Bash to include its shell functions and aliases.
(
    if [ -z "$BASH_VERSION" ]; then
        printf '%s\n' 'Shell evidence unavailable. Source this probe in Bash.'
        exit 2
    fi
    case "$OSTYPE:${MSYSTEM-}:${WSL_DISTRO_NAME-}" in
        msys*:*:*|cygwin*:*:*) family=git-bash ;;
        linux*:*:?*) family=wsl-bash ;;
        *) family=bash ;;
    esac
    printf 'shell=%s\nversion=%s\ncwd=%s\n' "$family" "$BASH_VERSION" "$PWD"
    printf 'os='
    uname -sr
    printf 'locale_charset='
    locale charmap
    for name in git python java docker curl grep sed awk pwsh powershell.exe cmd.exe wsl.exe; do
        kind="$(type -t "$name" 2>/dev/null || true)"
        printf 'command_%s=%s\n' "$name" "${kind:-unavailable}"
    done
    printf 'path_set=%s\n' "${PATH:+yes}"
)
