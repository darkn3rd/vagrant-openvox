#!/bin/sh
# Exercise both caller PATHs with no host mise installation or VMs required.
set -eu
cd "$(dirname "$0")/../.."
temp=$(mktemp -d)
trap 'rm -rf "$temp"' 0
export HOME="$temp"
export COLUMNS=80
export MISE_DATA_DIR="$temp/mise"
export MISE_SHIMS_DIR="$MISE_DATA_DIR/shims"
export MISE_INSTALLS_DIR="$MISE_DATA_DIR/installs"
bin="$temp/bin"
install="$MISE_INSTALLS_DIR/shellcheck/0.12.0"
mkdir -p "$bin" "$MISE_SHIMS_DIR" "$install"
for util in uname find sed awk; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v "$util")" > "$bin/$util"
  chmod +x "$bin/$util"
done
printf '#!/bin/sh\ntest "$@"\n' > "$bin/test"
chmod +x "$bin/test"
for tool in mise vagrant make gh VBoxManage; do
  printf '#!/bin/sh\nexit 0\n' > "$bin/$tool"
  chmod +x "$bin/$tool"
done
printf '#!/bin/sh\nexit 0\n' > "$install/shellcheck"
chmod 700 "$install/shellcheck"
cp "$install/shellcheck" "$MISE_SHIMS_DIR/shellcheck"
run_doctor() {
  # The standalone fixture may lack Vagrant's embedded Ruby.
  OPENVOX_CALLER_PATH="$1" sh scripts/doctor.sh > "$temp/report" || :
}
contains() { grep -F "$1" "$temp/report" >/dev/null || { cat "$temp/report"; exit 1; }; }

run_doctor "$MISE_SHIMS_DIR:$bin"
contains "[OK] shellcheck is on PATH (~/mise/shims/shellcheck)"
contains '[OK] mise shims are on PATH'
if grep -F '[WARN]' "$temp/report"; then exit 1; fi

printf '#!/bin/sh\necho "no version selected" >&2\necho "mise use -g shellcheck@0.12.0" >&2\nexit 1\n' > "$MISE_SHIMS_DIR/shellcheck"
run_doctor "$MISE_SHIMS_DIR:$bin"
contains "[OK] shellcheck is on PATH (~/mise/shims/shellcheck)"
contains '[WARN] shellcheck --version failed'
contains 'no version selected'
contains '           mise use -g shellcheck@0.12.0'

run_doctor "$bin"
contains '[FAIL] shellcheck is not on PATH'
contains '         shellcheck is installed by mise at'
contains '         ~/mise/installs/shellcheck/0.12.0/shellcheck'
contains '[WARN] mise shims directory is not on PATH'
contains '           eval "$(mise activate bash --shims)"'
contains '           eval "$(mise activate zsh --shims)"'
contains '           mise use --global shellcheck@latest'

cp "$install/shellcheck" "$bin/shellcheck"
run_doctor "$bin"
contains "[OK] shellcheck is on PATH (~/bin/shellcheck)"
contains '[WARN] mise shims directory is not on PATH'
echo 'Caller PATH and shim checks passed.'
