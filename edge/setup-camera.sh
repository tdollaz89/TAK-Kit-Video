#!/usr/bin/env bash
# Turns a Raspberry Pi with a camera into an edge node that streams to the kit.
# MediaMTX reads the Pi camera, encodes H.264 and pushes it to the kit over RTSP.
# If the kit is away or restarting it retries every few seconds on its own.
#
#   sudo edge/setup-camera.sh --kit 10.37.20.1 --name cam1
#   options: --size 1280x720  --fps 30  --bitrate 2000  (kbit/s)  --flip  (camera mounted upside down)
#   sudo edge/setup-camera.sh --uninstall
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
. "$HERE/lib/mediamtx.sh"
UNIT=kit-camera
CONF_DIR=/etc/kit-camera

need_root

usage() { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

if [ "${1:-}" = "--uninstall" ]; then
  say "Removing the camera stream"
  systemctl disable --now "$UNIT" >/dev/null 2>&1 || true
  rm -f "/etc/systemd/system/$UNIT.service"
  rm -rf "$CONF_DIR"
  systemctl daemon-reload
  # MediaMTX itself stays unless nothing else uses it
  [ -e /etc/systemd/system/mediamtx.service ] || rm -f "$MTX_BIN"
  say "Done."
  exit 0
fi

KIT="" NAME="" SIZE=1280x720 FPS=30 KBPS=2000 FLIP=false
while [ $# -gt 0 ]; do
  case "$1" in
    --kit) KIT=${2:-}; shift 2 ;;
    --name) NAME=${2:-}; shift 2 ;;
    --size) SIZE=${2:-}; shift 2 ;;
    --fps) FPS=${2:-}; shift 2 ;;
    --bitrate) KBPS=${2:-}; shift 2 ;;
    --flip) FLIP=true; shift ;;
    *) usage ;;
  esac
done
[ -n "$KIT" ] && [ -n "$NAME" ] || usage
[[ "$KIT" =~ ^[A-Za-z0-9.:-]{1,253}$ ]] || die "--kit must be the kit's address, like 10.37.20.1"
[[ "$NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$ ]] || die "--name must be 1 to 32 letters, numbers, dashes or underscores, like cam1 or north-gate"
[[ "$SIZE" =~ ^([0-9]{3,4})x([0-9]{3,4})$ ]] || die "--size must look like 1280x720"
W=${BASH_REMATCH[1]} H=${BASH_REMATCH[2]}
[[ "$FPS" =~ ^[0-9]{1,2}$ ]] && [ "$FPS" -ge 1 ] && [ "$FPS" -le 60 ] || die "--fps must be 1 to 60"
[[ "$KBPS" =~ ^[0-9]{3,5}$ ]] || die "--bitrate is in kbit/s, 100 to 99999"

if command -v rpicam-hello >/dev/null && ! rpicam-hello --list-cameras 2>&1 | grep -q "^[0-9] :"; then
  say "Warning: no camera found right now. Check the ribbon cable; the stream starts once the camera works."
fi

mtx_install
mtx_user

say "Writing the camera settings"
install -d -m 755 "$CONF_DIR"
cat > "$CONF_DIR/camera.yml" <<CONF
# Made by setup-camera.sh. Run it again to change these.
logLevel: info
logDestinations: [stdout]
api: false
# The camera is also viewable here directly, at rtsp://<this Pi>:8554/$NAME
rtspTransports: [tcp]
rtmp: false
hls: false
webrtc: false
srt: false
moq: false
playback: false

paths:
  $NAME:
    source: rpiCamera
    rpiCameraWidth: $W
    rpiCameraHeight: $H
    rpiCameraFPS: $FPS
    rpiCameraBitrate: $((KBPS * 1000))
    # a key frame every 2 seconds, so viewers and thumbnails start quickly
    rpiCameraIDRPeriod: $((FPS * 2))
    rpiCameraHFlip: $FLIP
    rpiCameraVFlip: $FLIP
    forward:
      - dest: rtsp://$KIT:8554/$NAME
CONF

groups=""; for g in video render; do getent group "$g" >/dev/null && groups="$groups $g"; done
mtx_unit "$UNIT" "$CONF_DIR/camera.yml" "SupplementaryGroups=$groups"
mtx_check "$UNIT"

say "Streaming $NAME to the kit"
echo "Watch it at rtsp://$KIT:8554/$NAME"
echo "Follow the log with: journalctl -u $UNIT -f"
