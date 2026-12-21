#!/usr/bin/env bash
# Sets up the kit's video server: MediaMTX receiving RTSP feeds from edge cameras.
#   sudo ./setup-video.sh              install or update
#   sudo ./setup-video.sh --uninstall  remove it (keeps nothing)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/mediamtx.sh"
UNIT=mediamtx
CONF_DIR=/etc/mediamtx
PORTS=(8554/tcp 8000:8001/udp 8189/udp 8189/tcp)

need_root

if [ "${1:-}" = "--uninstall" ]; then
  say "Removing the video server"
  systemctl disable --now "$UNIT" >/dev/null 2>&1 || true
  rm -f "/etc/systemd/system/$UNIT.service" "$MTX_BIN"
  rm -rf "$CONF_DIR"
  systemctl daemon-reload
  ufw_close "${PORTS[@]}"
  say "Done. ffmpeg was left installed."
  exit 0
fi
[ -z "${1:-}" ] || die "unknown option $1"

mtx_install
mtx_user

say "Installing the configuration"
install -d -m 755 "$CONF_DIR"
if [ -f "$CONF_DIR/mediamtx.yml" ] && ! cmp -s "$HERE/mediamtx.yml" "$CONF_DIR/mediamtx.yml"; then
  cp "$CONF_DIR/mediamtx.yml" "$CONF_DIR/mediamtx.yml.bak"
  say "Your previous settings are saved as $CONF_DIR/mediamtx.yml.bak"
fi
install -m 644 "$HERE/mediamtx.yml" "$CONF_DIR/mediamtx.yml"

# ffmpeg lets the Kit Console take a thumbnail of each live feed.
if ! command -v ffmpeg >/dev/null; then
  say "Installing ffmpeg for thumbnails"
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ffmpeg >/dev/null \
    || say "ffmpeg did not install. Video works, but the console will show no thumbnails."
fi

mtx_unit "$UNIT" "$CONF_DIR/mediamtx.yml" ""
ufw_allow "${PORTS[@]}"
mtx_check "$UNIT"

addrs=$(hostname -I 2>/dev/null | tr ' ' '\n' | grep -E '^[0-9.]+$' | grep -v '^127\.' || true)
say "Video server is running"
echo "Cameras push to, and viewers open:"
for a in $addrs; do echo "  rtsp://$a:8554/<camera name>"; done
echo "Set up each camera Pi with edge/setup-camera.sh from this repo."
