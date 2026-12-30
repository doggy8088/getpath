#!/bin/sh
# Exercise install, packaging and cleanup only in a disposable checkout.
set -eu
exec </dev/null
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --no-hardlinks . "$work/source tree"
cd -P "$work/source tree"
export HOME="$work/test home"
mkdir -p "$HOME"
make --version
make >default
make help >help-output
cmp default help-output
for task in help install build test lint fmt clean uninstall run dev test-site test-live; do
    grep -q "make $task " help-output
    make -n "$task" >/dev/null
done

make install
test -x "$HOME/.local/bin/getpath"
test ! -e "$HOME/.local/bin/gp"
make uninstall
test ! -e "$HOME/.local/bin/getpath"
export BIN_DIR="$HOME/custom bin"
if make install GP=invalid 2>/dev/null; then exit 1; fi
test ! -e "$BIN_DIR/getpath"
make install GP=yes
make install GP=no
file="-檔案 [1] & \$HOME.md"
touch "./$file"
test "$("$BIN_DIR/gp" -n "$file")" = "$PWD/$file"
test "$(make run FILE="$file")" = "$PWD/$file"
test "$(make run FILE="$PWD/$file")" = "$PWD/$file"
make uninstall
test ! -e "$BIN_DIR/getpath"
test ! -e "$BIN_DIR/gp"
test ! -L "$BIN_DIR/gp"

make build
"${PYTHON:-python3}" -m zipfile -e dist/getpath-cli.zip .
test "$(find getpath-cli -type f | wc -l)" -eq 6
for file in getpath getpath.ps1 install.sh install.ps1 README.md LICENSE; do
    test -s "getpath-cli/$file"
done
sh getpath-cli/install.sh --bin-dir "$BIN_DIR" --with-gp
test "$("$BIN_DIR/gp" -n .)" = "$PWD"
sh getpath-cli/install.sh --bin-dir "$BIN_DIR" --uninstall
touch dist/keep
make clean
make clean
test -e dist/keep
test ! -e dist/getpath-cli.zip

# Never let the workflow recursively dispatch itself. Verify parameters, run ID
# and failed-run propagation using a GitHub CLI stand-in inside this checkout.
mkdir tools
cat >tools/gh <<'SH'
#!/bin/sh
set -eu
case $1 in
    api)
        echo "$*" >request
        echo 'https://github.com/example/repo/actions/runs/12345' ;;
    run)
        test "$2 $3" = 'watch 12345'
        echo "$*" >watch
        exit "${RESULT:-0}" ;;
    *) exit 1 ;;
esac
SH
chmod +x tools/gh
export PATH="$PWD/tools:$PATH"
make test
grep -Fq 'ref=main' request
grep -Fq 'inputs[website_only]=false' request
grep -Fq 'inputs[published]=false' request
grep -Fq -- '--exit-status' watch
make test-site REF=feature/example
grep -Fq 'ref=feature/example' request
grep -Fq 'inputs[website_only]=true' request
make test-live
grep -Fq 'inputs[published]=true' request
if RESULT=1 make test >failed-log 2>&1; then exit 1; fi
echo 'Make targets passed.'
