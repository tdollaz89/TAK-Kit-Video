# Shared by setup-video.sh (the kit) and edge/setup-camera.sh (camera nodes).
# Installs one pinned MediaMTX release and checks it against the hashes below,
# so a changed download is refused instead of installed.

MTX_VERSION=v1.22.1
declare -A MTX_SHA256=(
  [arm64]=8e87db9faa4f875a1edbae708cfc817ded30ea24a0a249a7f30ae46015d53bf7
  [amd64]=654fefeaefacec7af6b439ab918cddef24189111a50a6df23ee29aa0c0c31d13
  [armv7]=59d3229af50547ee05d47f6ed4e5853b033676b820434f8a392f2fcde8ab4a7f
)
MTX_BIN=/usr/local/bin/mediamtx
MTX_USER=mediamtx

say() { printf '\033[1m==> %s\033[0m\n' "$*"; }
die() { printf '\033[31mError: %s\033[0m\n' "$*" >&2; exit 1; }

need_root() { [ "$(id -u)" -eq 0 ] || die "run this with sudo"; }

mtx_arch() {
  case "$(uname -m)" in
    aarch64|arm64) echo arm64 ;;
    x86_64|amd64) echo amd64 ;;
    armv7l) echo armv7 ;;
    *) die "MediaMTX has no build here for $(uname -m)" ;;
  esac
}

# Installs MediaMTX unless the pinned version is already there.
mtx_install() {
  local arch file tmp
  if [ -x "$MTX_BIN" ] && [ "$("$MTX_BIN" --version 2>/dev/null)" = "$MTX_VERSION" ]; then
    say "MediaMTX $MTX_VERSION is already installed"
    return
  fi
  arch=$(mtx_arch)
  file="mediamtx_${MTX_VERSION}_linux_${arch}.tar.gz"
  tmp=$(mktemp -d)
  say "Downloading MediaMTX $MTX_VERSION ($arch)"
  if [ -f "${MTX_TARBALL:-}" ]; then
    cp "$MTX_TARBALL" "$tmp/$file"   # for kits set up without internet: MTX_TARBALL=/path/to/$file
  else
    curl -fsSL --retry 3 -o "$tmp/$file" "https://github.com/bluenviron/mediamtx/releases/download/$MTX_VERSION/$file" \
      || { rm -rf "$tmp"; die "download failed. Check the internet connection, or set MTX_TARBALL to a copy of $file"; }
  fi
  echo "${MTX_SHA256[$arch]}  $tmp/$file" | sha256sum -c --status \
    || { rm -rf "$tmp"; die "$file does not match the expected checksum. Not installing it."; }
  tar -xzf "$tmp/$file" -C "$tmp" mediamtx
  install -m 755 "$tmp/mediamtx" "$MTX_BIN"
  rm -rf "$tmp"
}

mtx_user() {
  id "$MTX_USER" >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin "$MTX_USER"
}

# $1 = unit name, $2 = config file, $3 = extra [Service] lines
mtx_unit() {
  cat > "/etc/systemd/system/$1.service" <<CONF
[Unit]
Description=MediaMTX video server ($1)
After=network-online.target
Wants=network-online.target

[Service]
User=$MTX_USER
ExecStart=$MTX_BIN $2
Restart=always
RestartSec=3
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
CapabilityBoundingSet=
MemoryMax=512M
$3

[Install]
WantedBy=multi-user.target
CONF
  systemctl daemon-reload
  systemctl enable "$1" >/dev/null 2>&1
  systemctl restart "$1"
}

# Opens ports only if ufw is the active firewall. $@ = ufw port specs like 8554/tcp
ufw_allow() {
  command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "^Status: active" || return 0
  local p; for p in "$@"; do ufw allow "$p" comment "MediaMTX video" >/dev/null; done
  say "Firewall: opened $*"
}

ufw_close() {
  command -v ufw >/dev/null && ufw status 2>/dev/null | grep -q "^Status: active" || return 0
  local p; for p in "$@"; do ufw delete allow "$p" >/dev/null 2>&1 || true; done
}

# Waits up to 10 s for the unit to stay up.
mtx_check() {
  local i
  for i in 1 2 3 4 5 6 7 8 9 10; do
    sleep 1
    systemctl is-active --quiet "$1" || break
  done
  systemctl is-active --quiet "$1" || { journalctl -u "$1" -n 15 --no-pager >&2; die "$1 did not stay running. The log is above."; }
}
