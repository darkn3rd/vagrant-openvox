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
  if version=$("$tool" --version 2>/dev/null); then
    printf '  %s[OK]%s %s\n' "$green" "$reset" "$(printf '%s\n' "$version" | sed -n '1p')"
  else
    fail "$tool is missing or could not report its version" "$hint"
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
check_version shellcheck 'Run mise install to install ShellCheck.'
if ! command -v gh >/dev/null 2>&1; then
  warn 'gh is missing (used for GitHub releases)' 'Run mise install to install GitHub CLI.'
fi
if [ ! -x /opt/vagrant/embedded/bin/ruby ] || [ ! -f /opt/vagrant/embedded/bin/gem ]; then
  warn 'Vagrant Ruby or gem is missing at the Makefile path (unit tests)' \
    'Check the VAGRANT_RUBY and VAGRANT_GEM paths in the Makefile.'
fi

section 'Integration provider'
case "${PROVIDER:-virtualbox}" in
  virtualbox) check_version VBoxManage "$virtualbox_hint" ;;
  *) warn "Provider ${PROVIDER} selected" 'This doctor only checks VirtualBox.' ;;
esac

printf '\n%s error(s), %s warning(s)\n' "$errors" "$warnings"
[ "$errors" -eq 0 ]
