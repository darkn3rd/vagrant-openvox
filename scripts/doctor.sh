#!/bin/sh

errors=0
warnings=0
green='' red='' orange='' heading='' reset=''
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-}" != dumb ]; then
  green=$(printf '\033[32m')
  red=$(printf '\033[31m')
  heading=$(printf '\033[1;36m')
  reset=$(printf '\033[0m')
  if [ "$(tput colors 2>/dev/null || printf '0')" -ge 256 ]; then
    orange=$(printf '\033[38;5;214m')
  else
    orange=$(printf '\033[33m')
  fi
fi

section() {
  printf '\n%s=== %s ===%s\n' "$heading" "$1" "$reset"
}

fail() {
  printf '  %s[FAIL]%s %s\n         %s\n' "$red" "$reset" "$1" "$2"
  errors=$((errors + 1))
}

warn() {
  printf '  %s[WARN]%s %s\n         %s\n' "$orange" "$reset" "$1" "$2"
  warnings=$((warnings + 1))
}

check_version() {
  tool=$1
  hint=$2
  if ! executable=$(command -v "$tool" 2>/dev/null); then
    case "$tool" in shellcheck|gh) hint=$(mise_tool_hint "$tool" "$hint") ;; esac
    fail "$tool is not on PATH" "$hint"
  elif version=$("$executable" --version 2>/dev/null); then
    printf '  %s[OK]%s %s (%s)\n' "$green" "$reset" \
      "$(printf '%s\n' "$version" | sed -n '1p')" "$executable"
  else
    fail "$tool is missing or could not report its version" "$hint"
  fi
}

mise_installs_dir=${MISE_INSTALLS_DIR:-${MISE_DATA_DIR:-"$HOME/.local/share/mise"}/installs}

find_mise_tool() {
  tool=$1
  [ -d "$mise_installs_dir/$tool" ] || return 0
  find "$mise_installs_dir/$tool" -type f -name "$tool" -perm -111 -print 2>/dev/null | sed -n '1p'
}

mise_tool_hint() {
  tool=$1
  fallback=$2
  installed=$(find_mise_tool "$tool")
  if [ -n "$installed" ]; then
    if command -v mise >/dev/null 2>&1; then
      report=$(mise doctor --json 2>/dev/null || true)
      activated=$(printf '%s\n' "$report" | awk -F: '/"activated"/ { gsub(/[^a-z]/, "", $2); print $2; exit }')
      shims=$(printf '%s\n' "$report" | awk -F: '/"shims_on_path"/ { gsub(/[^a-z]/, "", $2); print $2; exit }')
      if [ "$activated" != true ] && [ "$shims" != true ]; then
        printf '%s is installed by mise at %s, but mise reports activated=%s and shims_on_path=%s. Select it globally with mise use --global %s@latest, then activate mise in your shell or add its shims to PATH; otherwise install it directly with brew install %s.' "$tool" "$installed" "$activated" "$shims" "$tool" "$tool"
      else
        printf '%s is installed by mise at %s but is not available on PATH. mise doctor reports activated=%s and shims_on_path=%s. Select it globally with mise use --global %s@latest and enable activation or shims, or install it directly with brew install %s.' "$tool" "$installed" "$activated" "$shims" "$tool" "$tool"
      fi
    else
      printf '%s exists at %s, but the mise command is not on PATH. Add mise to PATH, or install it directly with brew install %s.' "$tool" "$installed" "$tool"
    fi
  elif command -v brew >/dev/null 2>&1; then
    printf 'Install %s on PATH with brew install %s, or run mise run deps.' "$tool" "$tool"
  else
    printf '%s was not found on PATH or under %s. %s' "$tool" "$mise_installs_dir/$tool" "$fallback"
  fi
}

case "$(uname -s)" in
  Darwin)
    vagrant_hint='Run mise run deps to install Vagrant with Homebrew.'
    virtualbox_hint='Run brew install --cask virtualbox.'
    ;;
  *)
    vagrant_hint='Install Vagrant from https://developer.hashicorp.com/vagrant/install.'
    virtualbox_hint='Install VirtualBox from https://www.virtualbox.org/wiki/Downloads.'
    ;;
esac

printf 'OpenVox host doctor (%s %s)\n' "$(uname -s)" "$(uname -m)"
section 'Development tools'
check_version vagrant "$vagrant_hint"
check_version make 'Install GNU Make with your package manager.'
check_version shellcheck 'Install ShellCheck and ensure it is on PATH.'
check_version gh 'Install GitHub CLI and ensure it is on PATH.'
if [ ! -x /opt/vagrant/embedded/bin/ruby ] || [ ! -f /opt/vagrant/embedded/bin/gem ]; then
  fail 'Vagrant Ruby or gem is missing at the Makefile path (unit tests)' \
    'Check the VAGRANT_RUBY and VAGRANT_GEM paths in the Makefile.'
fi

section 'Integration provider'
case "${PROVIDER:-virtualbox}" in
  virtualbox) check_version VBoxManage "$virtualbox_hint" ;;
  *) warn "Provider ${PROVIDER} selected" 'This doctor only checks VirtualBox.' ;;
esac

printf '\n%s error(s), %s warning(s)\n' "$errors" "$warnings"
[ "$errors" -eq 0 ]
