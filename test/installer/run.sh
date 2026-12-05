#!/bin/sh
# Checks that install_openvox.sh picks the right release package for each
# operating system, using fake os-release files and dry-run mode.
set -u

here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../../lib/vagrant-openvox/scripts/install_openvox.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
failures=0

# expect NAME OS_RELEASE_CONTENT EXPECTED_SUBSTRING [script args...]
expect() {
  name="$1"; content="$2"; want="$3"; shift 3
  printf '%s\n' "$content" > "$tmp/os-release"
  out="$(OS_RELEASE_FILE="$tmp/os-release" sh "$script" -n "$@" 2>&1)"
  case "$out" in
    *"$want"*) echo "ok   $name" ;;
    *) echo "FAIL $name: wanted '$want' in:"; echo "$out" | sed 's/^/     /'; failures=$((failures + 1)) ;;
  esac
}

expect "debian 13" 'PRETTY_NAME="Debian GNU/Linux 13 (trixie)"
NAME="Debian GNU/Linux"
VERSION="13 (trixie)"
ID=debian
VERSION_ID="13"' "apt.voxpupuli.org/openvox8-release-debian13.deb"
expect "ubuntu 24.04 openvox9" 'ID=ubuntu
ID_LIKE=debian
VERSION_ID="24.04"' "openvox9-release-ubuntu24.04.deb" -c openvox9
expect "linux mint (noble)" 'ID=linuxmint
ID_LIKE="ubuntu debian"
VERSION_ID="22"
UBUNTU_CODENAME=noble' "openvox8-release-ubuntu24.04.deb"
expect "rocky 10" 'ID="rocky"
VERSION="10.1 (Red Quartz)"
ID_LIKE="rhel centos fedora"
VERSION_ID="10.1"' "yum.voxpupuli.org/openvox8-release-el-10.noarch.rpm"
expect "almalinux 9" 'ID="almalinux"
VERSION_ID="9.6"' "openvox8-release-el-9.noarch.rpm"
expect "oracle linux 8" 'ID="ol"
VERSION_ID="8.10"' "openvox8-release-el-8.noarch.rpm"
expect "fedora 44" 'ID=fedora
VERSION_ID=44' "openvox8-release-fedora-44.noarch.rpm"
expect "amazon 2023" 'ID="amzn"
VERSION_ID="2023"' "openvox8-release-amazon-2023.noarch.rpm"
expect "sles 15" 'ID="sles"
VERSION_ID="15.6"' "openvox8-release-sles-15.noarch.rpm"
expect "unknown rhel-like" 'ID="someel"
ID_LIKE="rhel"
VERSION_ID="9.2"' "openvox8-release-el-9.noarch.rpm"
expect "platform override" 'ID=gentoo' "openvox8-release-el-9.noarch.rpm" -P el-9
expect "release url override" 'ID=debian
VERSION_ID=12' "dpkg -i" -u https://mirror.example/openvox8-release-debian12.deb
expect "pinned rpm version" 'ID=fedora
VERSION_ID=44' "install -y openvox-agent-8.23.1" -v 8.23.1
expect "pinned deb version" 'ID=debian
VERSION_ID=12
VERSION="12 (bookworm)"' "openvox-agent=8.23.1-" -v 8.23.1
expect "extra packages" 'ID=debian
VERSION_ID=12' "openvox-agent openvox-server" -p openvox-server
expect "unsupported os" 'ID=gentoo' "unsupported operating system 'gentoo'"
expect "bad collection" 'ID=debian
VERSION_ID=12' "collection must look like openvox8" -c puppet8

if [ "$failures" -ne 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all installer checks passed"
