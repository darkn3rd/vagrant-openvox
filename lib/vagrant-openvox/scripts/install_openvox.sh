#!/bin/sh
# Install OpenVox packages from the Vox Pupuli package repositories.
#
# Usage: install_openvox.sh [options]
#   -c COLLECTION   Package collection: openvox7, openvox8, openvox9 (default: openvox8)
#   -v VERSION      openvox-agent version such as 8.23.1, or "latest" (default: latest)
#   -p PACKAGES     Extra packages to install, space separated (e.g. "openvox-server")
#   -P PLATFORM     Skip detection and use this repository platform, such as
#                   el-9, fedora-44, amazon-2023, sles-15, debian12, ubuntu24.04
#   -u URL          Use this URL for the release package instead of the
#                   one derived from the collection and platform
#   -n              Dry run: print the commands that would run, change nothing
#
# Environment:
#   OPENVOX_APT_BASE   apt repository base (default: https://apt.voxpupuli.org)
#   OPENVOX_YUM_BASE   yum repository base (default: https://yum.voxpupuli.org)
#   OS_RELEASE_FILE    os-release file to read (default: /etc/os-release)
#
# Must run as root. Works with POSIX sh.

set -eu

OV_COLLECTION="openvox8"
OV_VERSION="latest"
OV_EXTRA_PACKAGES=""
OV_PLATFORM=""
OV_RELEASE_URL=""
OV_DRY_RUN=0
OV_APT_BASE="${OPENVOX_APT_BASE:-https://apt.voxpupuli.org}"
OV_YUM_BASE="${OPENVOX_YUM_BASE:-https://yum.voxpupuli.org}"
OV_OS_RELEASE="${OS_RELEASE_FILE:-/etc/os-release}"

log()  { echo "openvox-install: $*"; }
fail() { echo "openvox-install: ERROR: $*" >&2; exit 1; }

run() {
  if [ "$OV_DRY_RUN" -eq 1 ]; then
    echo "+ $*"
  else
    "$@"
  fi
}

while getopts "c:v:p:P:u:n" opt; do
  case "$opt" in
    c) OV_COLLECTION="$OPTARG" ;;
    v) OV_VERSION="$OPTARG" ;;
    p) OV_EXTRA_PACKAGES="$OPTARG" ;;
    P) OV_PLATFORM="$OPTARG" ;;
    u) OV_RELEASE_URL="$OPTARG" ;;
    n) OV_DRY_RUN=1 ;;
    *) fail "unknown option" ;;
  esac
done

case "$OV_COLLECTION" in
  openvox[0-9]*) ;;
  *) fail "collection must look like openvox8, got '$OV_COLLECTION'" ;;
esac

if [ "$OV_DRY_RUN" -eq 0 ] && [ "$(id -u)" -ne 0 ]; then
  fail "must run as root"
fi

# Map an Ubuntu codename to its version, for Ubuntu derivatives such as Mint
# or Pop!_OS that report their own VERSION_ID.
ubuntu_version_for() {
  case "$1" in
    bionic)   echo "18.04" ;;
    focal)    echo "20.04" ;;
    jammy)    echo "22.04" ;;
    noble)    echo "24.04" ;;
    plucky)   echo "25.04" ;;
    resolute) echo "26.04" ;;
    *)        echo "" ;;
  esac
}

# Prints one field of the os-release file.
os_release_field() {
  (
    # shellcheck disable=SC1090
    . "$OV_OS_RELEASE"
    eval "printf '%s' \"\${$1:-}\""
  )
}

# Sets OV_FAMILY (apt, yum, zypper) and OV_PLATFORM (repository platform name).
detect_platform() {
  if [ -n "$OV_PLATFORM" ]; then
    case "$OV_PLATFORM" in
      debian*|ubuntu*) OV_FAMILY="apt" ;;
      sles-*)          OV_FAMILY="zypper" ;;
      el-*|fedora-*|amazon-*|redhatfips-*) OV_FAMILY="yum" ;;
      *) fail "unrecognised platform '$OV_PLATFORM'" ;;
    esac
    return
  fi

  [ -r "$OV_OS_RELEASE" ] || fail "cannot read $OV_OS_RELEASE; set the platform explicitly"

  # Read os-release in a subshell: it defines names such as VERSION and
  # NAME that would otherwise clobber this script's variables.
  os_id="$(os_release_field ID)"
  os_like="$(os_release_field ID_LIKE)"
  os_ver="$(os_release_field VERSION_ID)"
  os_codename="$(os_release_field UBUNTU_CODENAME)"
  os_major="${os_ver%%.*}"

  case "$os_id" in
    debian)
      [ -n "$os_major" ] || fail "Debian testing/unstable has no VERSION_ID; set the platform explicitly"
      OV_FAMILY="apt"; OV_PLATFORM="debian${os_major}" ;;
    ubuntu)
      OV_FAMILY="apt"; OV_PLATFORM="ubuntu${os_ver}" ;;
    rhel|centos|rocky|almalinux|ol|oracle|scientific|eurolinux|circle|cloudlinux|navy|virtuozzo)
      OV_FAMILY="yum"; OV_PLATFORM="el-${os_major}" ;;
    fedora)
      OV_FAMILY="yum"; OV_PLATFORM="fedora-${os_major}" ;;
    amzn)
      OV_FAMILY="yum"; OV_PLATFORM="amazon-${os_major}" ;;
    sles|sled|opensuse-leap)
      OV_FAMILY="zypper"; OV_PLATFORM="sles-${os_major}" ;;
    *)
      case " $os_like " in
        *" ubuntu "*)
          uver="$(ubuntu_version_for "$os_codename")"
          [ -n "$uver" ] || fail "cannot map $os_id to an Ubuntu release; set the platform explicitly"
          OV_FAMILY="apt"; OV_PLATFORM="ubuntu${uver}" ;;
        *" debian "*)
          dver=""
          [ -r /etc/debian_version ] && dver="$(cut -d. -f1 /etc/debian_version)"
          case "$dver" in
            [0-9]*) OV_FAMILY="apt"; OV_PLATFORM="debian${dver}" ;;
            *) fail "cannot map $os_id to a Debian release; set the platform explicitly" ;;
          esac ;;
        *" rhel "*|*" centos "*|*" fedora "*)
          OV_FAMILY="yum"; OV_PLATFORM="el-${os_major}" ;;
        *" suse "*)
          OV_FAMILY="zypper"; OV_PLATFORM="sles-${os_major}" ;;
        *)
          fail "unsupported operating system '${os_id:-unknown}'; set the platform explicitly" ;;
      esac ;;
  esac
}

release_url() {
  if [ -n "$OV_RELEASE_URL" ]; then
    echo "$OV_RELEASE_URL"
  elif [ "$OV_FAMILY" = "apt" ]; then
    echo "${OV_APT_BASE}/${OV_COLLECTION}-release-${OV_PLATFORM}.deb"
  else
    echo "${OV_YUM_BASE}/${OV_COLLECTION}-release-${OV_PLATFORM}.noarch.rpm"
  fi
}

download() {
  url="$1"; dest="$2"
  if command -v curl >/dev/null 2>&1; then
    run curl -fsSL --retry 3 -o "$dest" "$url"
  elif command -v wget >/dev/null 2>&1; then
    run wget -q -O "$dest" "$url"
  else
    fail "neither curl nor wget is available to download $url"
  fi
}

install_apt() {
  export DEBIAN_FRONTEND=noninteractive
  url="$(release_url)"
  deb="/tmp/${OV_COLLECTION}-release.deb"

  if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    run apt-get update -q
    run apt-get install -y -q ca-certificates curl
  fi

  log "adding repository from $url"
  download "$url" "$deb"
  run dpkg -i "$deb"
  run rm -f "$deb"
  run apt-get update -q

  agent="openvox-agent"
  if [ "$OV_VERSION" != "latest" ]; then
    if [ "$OV_DRY_RUN" -eq 1 ]; then
      agent="openvox-agent=${OV_VERSION}-<release>"
    else
      full="$(apt-cache madison openvox-agent | awk -v v="$OV_VERSION" '$3 ~ "^"v"-" { print $3; exit }')"
      [ -n "$full" ] || fail "openvox-agent $OV_VERSION is not available in $OV_COLLECTION for $OV_PLATFORM"
      agent="openvox-agent=${full}"
    fi
  fi

  # shellcheck disable=SC2086
  run apt-get install -y -q --allow-downgrades "$agent" $OV_EXTRA_PACKAGES
}

install_yum() {
  url="$(release_url)"
  if command -v dnf >/dev/null 2>&1; then pm="dnf"; else pm="yum"; fi

  if rpm -q "${OV_COLLECTION}-release" >/dev/null 2>&1; then
    log "${OV_COLLECTION}-release is already installed"
  else
    log "adding repository from $url"
    run rpm -Uvh "$url"
  fi

  if [ "$OV_VERSION" = "latest" ]; then
    # shellcheck disable=SC2086
    run $pm install -y openvox-agent $OV_EXTRA_PACKAGES
    run $pm upgrade -y openvox-agent || true
  else
    # dnf install moves an installed package up but not down, so fall back
    # to a downgrade when a newer version is already present.
    # shellcheck disable=SC2086
    run $pm install -y "openvox-agent-${OV_VERSION}" $OV_EXTRA_PACKAGES \
      || run $pm downgrade -y "openvox-agent-${OV_VERSION}"
  fi
}

install_zypper() {
  url="$(release_url)"
  if rpm -q "${OV_COLLECTION}-release" >/dev/null 2>&1; then
    log "${OV_COLLECTION}-release is already installed"
  else
    log "adding repository from $url"
    run rpm -Uvh "$url"
  fi
  run zypper --non-interactive --gpg-auto-import-keys refresh

  agent="openvox-agent"
  [ "$OV_VERSION" = "latest" ] || agent="openvox-agent-${OV_VERSION}"
  # shellcheck disable=SC2086
  run zypper --non-interactive install --oldpackage "$agent" $OV_EXTRA_PACKAGES
}

detect_platform
log "collection=$OV_COLLECTION version=$OV_VERSION platform=$OV_PLATFORM family=$OV_FAMILY"

case "$OV_FAMILY" in
  apt)    install_apt ;;
  yum)    install_yum ;;
  zypper) install_zypper ;;
esac

if [ "$OV_DRY_RUN" -eq 0 ]; then
  log "installed $(/opt/puppetlabs/bin/puppet --version)"
fi
