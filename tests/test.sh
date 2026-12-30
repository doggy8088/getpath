#!/bin/sh
set -eu
exec </dev/null
unset CDPATH WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE WSL_DISTRO_NAME WSL_INTEROP
root=$(cd -P "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd -P "$tmp"
base=$PWD
mkdir tools 'real dir' 'alt' 'alt/real dir'
file="real dir/規格 [1] & \$HOME.txt"
touch "$file" ./-n ./--help 'real dir/.hidden'
ln -s 'real dir' alias
ln -s "$file" link
ln -s missing broken
export CDPATH="$base/alt"

# Restrict PATH to our test doubles. Never replace the developer's clipboard.
run() {
    PATH="$base/tools" "$root/getpath" "$@" >out 2>err
}
expect_path() {
    expected=$1; shift
    run --no-copy "$@"
    printf '%s\n' "$expected" | cmp - out
    test ! -s err
}
expect_error() {
    code=$1; shift
    status=0
    run "$@" || status=$?
    test "$status" = "$code" && test ! -s out && test -s err || {
        printf 'Expected error %s for %s, got %s\n' "$code" "$*" "$status" >&2
        exit 1
    }
}

expect_path / /
expect_path "$base" .
expect_path "${base%/*}" ..
expect_path "$base" 'alias/..'
expect_path "$base/real dir" 'alias/.'
expect_path "$base/alias" 'alias///'
expect_path "$base/link" link
expect_path "$base/$file" "$file"
expect_path "$base/$file" "$base/alias/${file##*/}"
expect_path "$base/real dir/.hidden" './real dir//.hidden'
expect_path "$base/-n" -- -n
expect_path "$base/--help" -- --help
newline='
'
mkdir "dir$newline"
touch "dir$newline/end$newline"
expect_path "$base/dir$newline/end$newline" "dir$newline/end$newline"
expect_error 1 missing
expect_error 1 broken
expect_error 1 "$file/"
expect_error 2
expect_error 2 ''
expect_error 2 . .
expect_error 2 -n
run --help
grep -q 'Usage: getpath' out
test ! -s err
run -h
grep -q 'Usage: getpath' out
test ! -s err
run "$file"
printf '%s\n' "$base/$file" | cmp - out
grep -q 'clipboard unavailable' err

cat > mock <<'MOCK'
#!/bin/sh
echo "${0##*/} $*" >>calls
cat >clipboard
echo 'unwanted output'
echo 'unwanted error' >&2
test "${FAIL_TOOL:-}" != "${0##*/}"
MOCK
chmod +x mock
cat > tools/uname <<'MOCK'
#!/bin/sh
printf '%s\n' "$TEST_OS"
MOCK
chmod +x tools/uname
ln -s "$(command -v cat)" tools/cat
for tool in pbcopy powershell.exe wl-copy xclip xsel; do ln -s ../mock "tools/$tool"; done
expect_path "$base" .
expect_error 1 missing
test ! -f calls
check_copy() {
    : > calls
    run "$file"
    printf '%s\n' "$base/$file" | cmp - out
    printf '%s' "$base/$file" | cmp - clipboard
    test ! -s err
    tail -n 1 calls | grep -Fq "$1"
}
export WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 TEST_OS=Darwin
check_copy pbcopy
export TEST_OS=MINGW64_NT
check_copy 'powershell.exe -NoProfile'
export TEST_OS='Linux 6.6-microsoft-standard-WSL2'
check_copy 'powershell.exe -NoProfile'
export TEST_OS=Linux WSL_INTEROP=/run/WSL/test
check_copy 'powershell.exe -NoProfile'
unset WSL_INTEROP
export WSL_DISTRO_NAME=Ubuntu
check_copy 'powershell.exe -NoProfile'
if command -v iconv >/dev/null 2>&1; then
    ln -s "$(command -v iconv)" tools/iconv
    ln -s ../mock tools/clip.exe
    export FAIL_TOOL=powershell.exe
    run "$file"
    printf '%s' "$base/$file" | iconv -f UTF-8 -t UTF-16LE | cmp - clipboard
    test ! -s err
    unset FAIL_TOOL
fi
unset WSL_DISTRO_NAME
check_copy 'wl-copy --type text/plain'
export FAIL_TOOL=wl-copy
check_copy 'xclip -selection clipboard'
unset WAYLAND_DISPLAY
export FAIL_TOOL=xclip
check_copy 'xsel --clipboard --input'
unset DISPLAY FAIL_TOOL
export XDG_SESSION_TYPE=wayland
check_copy 'wl-copy --type text/plain'
unset XDG_SESSION_TYPE

export HOME="$base/test home"
installer=$root/install.sh
dest=$HOME/.local/bin/getpath
sh "$installer" --help | grep -q 'Usage: sh install.sh'
for option in --unknown --bin-dir; do
    code=0
    sh "$installer" "$option" >out 2>err || code=$?
    test "$code" -eq 2
    grep -q 'Usage:' err
done
if sh "$installer" --bin-dir relative 2>err; then exit 1; fi
if sh "$installer" --bin-dir "$root" 2>err; then exit 1; fi
if sh "$installer" --force --uninstall 2>err; then exit 1; fi
test ! -e "$dest"
sh "$installer"
test ! -e "$HOME/.local/bin/gp"
sh "$installer"
test -x "$dest"
"$dest" -n "$file" >installed-out
printf '%s\n' "$base/$file" | cmp - installed-out
sh "$installer" --uninstall
test ! -e "$dest"
printf '%s' unrelated >"$dest"
if sh "$installer" 2>err || sh "$installer" --uninstall 2>err; then exit 1; fi
printf '%s' unrelated | cmp - "$dest"
sh "$installer" --force
cmp "$root/getpath" "$dest"
sh "$installer" --bin-dir "$base/tools" --with-gp
sh "$installer" --bin-dir "$base/tools" --with-gp
sh "$installer" --bin-dir "$base/tools" --no-gp
test -x tools/getpath
test "$(readlink tools/gp)" = getpath
tools/gp -n "$file" >gp-out
cmp installed-out gp-out
sh "$installer" --bin-dir "$base/tools" --uninstall
test ! -e tools/getpath
test ! -L tools/gp
printf '%s' 'other command' >tools/gp
if sh "$installer" --bin-dir "$base/tools" --with-gp --force 2>err; then exit 1; fi
sh "$installer" --bin-dir "$base/tools" --no-gp
sh "$installer" --bin-dir "$base/tools" --uninstall
printf '%s' 'other command' | cmp - tools/gp
if sh "$installer" --with-gp --no-gp 2>err; then exit 1; fi
if sh "$installer" --uninstall --no-gp 2>err; then exit 1; fi
ln -s "$dest" tools/getpath
if sh "$installer" --bin-dir "$base/tools" --force 2>err; then exit 1; fi
test -L tools/getpath
mkdir -p 'conflict/getpath'
if sh "$installer" --bin-dir "$base/conflict" --force 2>err; then exit 1; fi
test -d conflict/getpath
mkdir -p 'dangling'
ln -s other dangling/gp
if sh "$installer" --bin-dir "$base/dangling" --with-gp 2>err; then exit 1; fi
test "$(readlink dangling/gp)" = other
test ! -e dangling/getpath
printf '%s\n' 'Shell tests passed.'
