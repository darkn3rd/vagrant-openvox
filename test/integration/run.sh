#!/bin/sh
# Brings up the examples on real VMs, checks what OpenVox did on each guest,
# and destroys the VMs again.
#
# Usage: test/integration/run.sh [apply] [agent]     (default: both)
#
# Environment:
#   PROVIDER          Vagrant provider (default: virtualbox)
#   OPENVOX_PIN       an older openvox-agent version, such as 8.33.1: the
#                     apply test then also checks that pinning it downgrades
#   KEEP=1            leave the VMs running afterwards, for debugging
#   DEBIAN_BOX, ROCKY_BOX   boxes for the apply example
#   BOX                     box for the agent example
#
# Each example keeps its Vagrant state in .vagrant-integration/, so VMs you
# brought up yourself from examples/ are left alone.
set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
provider="${PROVIDER:-virtualbox}"
failures=0
current=""

log()  { echo "==> $*"; }
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*"; failures=$((failures + 1)); }

# vagrant in the example's directory, with this test's own state directory
v() {
  (cd "$root/examples/$current" &&
    VAGRANT_DOTFILE_PATH="$root/.vagrant-integration/$current" vagrant "$@")
}

machines() {
  v status --machine-readable | awk -F, '$3 == "state" { print $2 }'
}

# guest_run MACHINE COMMAND: run COMMAND as root on MACHINE, print stdout
guest_run() {
  v ssh "$1" -c "sudo sh -c '$2'" 2>/dev/null | tr -d '\r'
}

# expect_output NAME TEXT OUTPUT
expect_output() {
  case "$3" in
    *"$2"*) pass "$1" ;;
    *) fail "$1: wanted '$2', got: $(echo "$3" | tail -5)" ;;
  esac
}

destroy() {
  [ -n "$current" ] || return 0
  if [ "${KEEP:-0}" = "1" ]; then
    log "KEEP=1: leaving the $current VMs running"
  else
    log "destroying the $current VMs"
    v destroy -f >/dev/null 2>&1
  fi
  current=""
}
trap destroy EXIT
trap 'destroy; exit 130' INT TERM

test_apply() {
  current="apply"
  log "apply: vagrant up --provider $provider"
  if ! v up --provider "$provider"; then
    fail "apply: vagrant up"
    destroy
    return
  fi

  for m in $(machines); do
    out="$(guest_run "$m" "cat /etc/motd.d/openvox")"
    expect_output "apply/$m: puppet apply wrote the motd file" "Configured by OpenVox" "$out"
    expect_output "apply/$m: fact from Vagrant reached the catalog" "role: demo" "$out"
  done

  log "apply: vagrant provision (should skip the install)"
  out="$(v provision 2>&1)"
  for m in $(machines); do
    expect_output "apply/$m: re-provision skips the install" "$m: OpenVox" "$(echo "$out" | grep 'is already installed')"
  done

  if [ -n "${OPENVOX_PIN:-}" ]; then
    log "apply: vagrant provision with version $OPENVOX_PIN"
    if OPENVOX_VERSION="$OPENVOX_PIN" v provision; then
      for m in $(machines); do
        out="$(guest_run "$m" "/opt/puppetlabs/bin/puppet --version")"
        expect_output "apply/$m: pinned to $OPENVOX_PIN" "$OPENVOX_PIN" "$out"
      done
    else
      fail "apply: provision with version $OPENVOX_PIN"
    fi
  fi

  destroy
}

test_agent() {
  current="agent"
  log "agent: vagrant up --provider $provider"
  if ! v up --provider "$provider"; then
    fail "agent: vagrant up"
    destroy
    return
  fi

  out="$(guest_run openvox "systemctl is-active puppetserver")"
  expect_output "agent/openvox: puppetserver is running" "active" "$out"

  out="$(guest_run agent1 "cat /etc/openvox-agent-was-here")"
  expect_output "agent/agent1: catalog from the server was applied" "Managed by openvox.openvox.test" "$out"

  log "agent: vagrant provision agent1 (should skip the install)"
  out="$(v provision agent1 2>&1)"
  expect_output "agent/agent1: re-provision skips the install" "is already installed" "$out"
  expect_output "agent/agent1: re-provision runs the agent again" "Applied catalog" "$out"

  destroy
}

[ $# -gt 0 ] || set -- apply agent
for example in "$@"; do
  case "$example" in
    apply) test_apply ;;
    agent) test_agent ;;
    *) fail "unknown example '$example'" ;;
  esac
done

if [ "$failures" -ne 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all integration checks passed"
