# TAK Kit Video

Live video for the TAK kits. Camera Pis ("edge nodes") push RTSP feeds to the kit,
and anyone on the kit's networks can watch them in ATAK, WinTAK or VLC.
The [Kit Console](https://github.com/tdollaz89/TAK-Kit-Console) lists the live feeds with a thumbnail of each.

```
camera Pi ──RTSP push──▶  kit (MediaMTX :8554)  ◀──RTSP── ATAK / WinTAK / VLC
camera Pi ──RTSP push──▶          │
                                  └── Kit Console: feed list + thumbnails
```

Both sides run [MediaMTX](https://github.com/bluenviron/mediamtx) v1.22.1. The scripts download that exact
release and refuse it unless it matches the checksum written in `lib/mediamtx.sh`.

## On the kit

```
git clone https://github.com/tdollaz89/TAK-Kit-Video.git
cd TAK-Kit-Video
sudo ./setup-video.sh
```

This installs MediaMTX as the `mediamtx` service, running as its own user, with the settings in
[`mediamtx.yml`](mediamtx.yml). It also installs ffmpeg, which the Kit Console uses for thumbnails.
If ufw is on, it opens 8554/tcp (RTSP), 8000-8001/udp (RTP and RTCP) and 8189 UDP and TCP (WebRTC, for playing feeds in the console).

- RTSP for cameras and TAK apps, plus WebRTC so the Kit Console can play feeds in the browser. WebRTC's web side only answers on the kit itself; the console passes each request on after checking the login. RTMP, HLS and SRT are off.
- Access is open, with no passwords to publish or watch, so keep the kit's Wi-Fi password private.
- The control API listens only on the kit itself, at 127.0.0.1:9997, for the Kit Console.
- If a camera name is already live, a second camera using the same name is refused instead of taking the feed over.

Run the script again to update. If you edited `/etc/mediamtx/mediamtx.yml`, your copy is saved as `mediamtx.yml.bak` first.
`sudo ./setup-video.sh --uninstall` removes the video server and leaves ffmpeg installed.

## On each camera Pi

The camera Pi needs a Pi camera (CSI ribbon) and a 64-bit or 32-bit Raspberry Pi OS, and must be able to reach the kit, for example on the kit's Wi-Fi.

```
git clone https://github.com/tdollaz89/TAK-Kit-Video.git
cd TAK-Kit-Video
sudo edge/setup-camera.sh --kit 10.37.20.1 --name cam1
```

| Option | Default | |
|---|---|---|
| `--kit` | (required) | The kit's address as this Pi sees it |
| `--name` | (required) | Feed name, such as `cam1` or `north-gate`. Must be different on every camera |
| `--size` | `1280x720` | Picture size |
| `--fps` | `30` | Frames per second |
| `--bitrate` | `2000` | kbit/s. About 2000 suits 720p on shared Wi-Fi |
| `--flip` | off | Rotates the picture 180° for a camera mounted upside down |

MediaMTX reads the camera directly and encodes H.264. A Pi 4 or Zero 2 uses the hardware encoder; a Pi 5 has none, so it encodes in software. A key frame every 2 seconds keeps start-up quick for viewers and thumbnails.

If the kit is off or out of range, the camera retries every 5 seconds and resumes by itself.
Run the script again with new options to change settings. `sudo edge/setup-camera.sh --uninstall` stops streaming.

## Watching

Open `rtsp://<kit address>:8554/<name>`:

- **ATAK and WinTAK:** in the video tool, add a new video (alias) with the RTSP address.
- **VLC:** Media → Open Network Stream.

The Kit Console's Video card lists every live feed with its address, ready to copy. Click a thumbnail to watch it live in the browser.

## Checking

```
systemctl status mediamtx          # on the kit
journalctl -u mediamtx -f
systemctl status kit-camera        # on a camera Pi
journalctl -u kit-camera -f
```
