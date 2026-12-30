#!/bin/sh
set -eu

usage() {
    printf '%s\n' 'Usage: sh install.sh [--bin-dir DIR] [--with-gp | --no-gp] [--force | --uninstall]' \
        '  --bin-dir DIR  Use an absolute directory (default: ~/.local/bin).' \
        '  --with-gp      Install gp as a shortcut for getpath without prompting.' \
        '  --no-gp        Skip the prompt and leave gp unchanged.' \
        '  --force        Replace an existing regular file, including the original macOS script.' \
        '  --uninstall    Remove getpath and its gp shortcut.'
}

fail() {
    printf 'install.sh: %s\n' "$1" >&2
    exit 1
}

bin_dir=${HOME:?}/.local/bin
action=install
gp=ask
while [ "$#" -gt 0 ]; do
    case $1 in
        --bin-dir) [ "$#" -ge 2 ] || { usage >&2; exit 2; }
            bin_dir=$2; shift ;;
        --with-gp|--no-gp)
            [ "$gp" = ask ] || { usage >&2; exit 2; }
            gp=$1 ;;
        --force|--uninstall)
            [ "$action" = install ] || { usage >&2; exit 2; }
            action=$1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
if [ "$action" = --uninstall ] && [ "$gp" != ask ]; then usage >&2; exit 2; fi
case $bin_dir in
    /*) ;;
    *) fail '--bin-dir requires an absolute path.' ;;
esac

source_dir=$(CDPATH='' cd -P "$(dirname "$0")" && pwd -P)
dest=$bin_dir/getpath
shortcut=$bin_dir/gp
gp_launcher() {
    cat <<'LAUNCHER'
#!/bin/sh
# getpath shortcut for Git Bash
exec "${0%/*}/getpath" "$@"
LAUNCHER
}
owns_gp() {
    if [ -L "$shortcut" ]; then
        [ "$(readlink "$shortcut")" = getpath ]
    else
        [ -f "$shortcut" ] && gp_launcher | cmp -s - "$shortcut"
    fi
}
if [ -d "$bin_dir" ] && [ "$(cd -P "$bin_dir" && pwd -P)" = "$source_dir" ]; then
    fail 'The installation directory cannot be the source directory.'
fi
if [ -L "$dest" ] || { [ -e "$dest" ] && [ ! -f "$dest" ]; }; then
    fail "Refusing to replace a symlink or non-regular file: $dest"
fi
if [ -f "$dest" ] && ! grep -Fqx '# getpath - https://github.com/doggy8088/getpath' "$dest"; then
    [ "$action" = --force ] || fail "Unrecognized file: $dest. Back it up before using --force to replace it."
fi

if [ "$action" = --uninstall ]; then
    if owns_gp; then rm "$shortcut"; fi
    rm -f "$dest"
    printf 'Removed: %s\n' "$dest"
    exit 0
fi

if [ "$gp" = ask ] && [ -t 0 ] && ! owns_gp; then
    printf 'Install gp as a shortcut for getpath in %s? [y/N] ' "$bin_dir" >&2
    answer=
    IFS= read -r answer || :
    case $answer in [yY]|[yY][eE][sS]) gp=--with-gp ;; esac
fi
if [ "$gp" = --with-gp ] && ! owns_gp && { [ -e "$shortcut" ] || [ -L "$shortcut" ]; }; then
    fail "Refusing to replace $shortcut. Use --no-gp to install getpath alone."
fi

mkdir -p "$bin_dir"
tmp=$(mktemp "$bin_dir/.getpath.XXXXXX")
trap 'rm -f "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
cp "$source_dir/getpath" "$tmp"
chmod 755 "$tmp"
mv -f "$tmp" "$dest"
printf 'Installed: %s\n' "$dest"
if [ "$gp" = --with-gp ] && ! owns_gp; then
    case $(uname -s) in
        MINGW*|MSYS*)
            # Windows may not allow symlinks. A launcher also tracks upgrades.
            tmp=$(mktemp "$bin_dir/.gp.XXXXXX")
            gp_launcher >"$tmp"
            chmod 755 "$tmp"
            mv "$tmp" "$shortcut" ;;
        *) ln -s getpath "$shortcut" ;;
    esac
    printf 'Installed: %s -> getpath\n' "$shortcut"
    printf '%s\n' 'Run "type gp" to check whether your shell has a higher-priority alias.'
fi
case :$PATH: in
    *:"$bin_dir":*) ;;
    *) printf 'Add this directory to PATH: %s\n' "$bin_dir" ;;
esac
