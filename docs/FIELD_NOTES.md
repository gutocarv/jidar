# jidar — field notes

[Português](NOTAS_DE_CAMPO.md)

Real problems met on two installs (Raspberry Pi 4, Raspberry Pi OS, Python 3.11+, ReSpeaker 2886:0018) and what fixed each. Items marked ✔ are applied by `station/install.sh`.

## Driver and permissions
1. ✔ `AttributeError: 'array.array' has no attribute 'tostring'` (Python 3.11+): in `tuning.py`, replace `.tostring()` with `.tobytes()`.
2. ✔ `USBError Errno 13 Access denied`: udev rule `99-respeaker.rules` with `MODE="0666"` for `2886:0018`; reload and replug the cable. Run **without** `sudo` (pyusb is not visible under sudo).
3. ✔ `pip install pyusb websockets --break-system-packages`.
4. ✔ Run the scripts from inside the `usb_4_mic_array` folder (otherwise `ModuleNotFoundError: tuning`).

## Ports
5. Port 8080 is often taken by another service (BirdNET-Pi's gotty): the dashboard uses **8181**; WebSocket on 8765. If "port in use": `pkill -f dashboard_server.py`.

## Detector database
6. ✔ "Database is busy / locked": `PRAGMA journal_mode=WAL;` on `birds.db` and read with `?mode=ro` and `timeout=10`.
7. ✔ BirdSuite: the `detections` table has **no `Com_Name`** column. `correlate.py` selects only `Date, Time, Sci_Name, Confidence, File_Name` and falls back to the scientific name when no Portuguese name is available.
8. ✔ The label reader accepts a `{scientific: name}` dict and a list of `Scientific_Name` strings.

## Correlation
9. ✔ The ReSpeaker's voice detector (`is_voice`) never fired on the Pis tested. With `min_voice_fraction` > 0 everything lands in `baixa_atividade`: use `0.0`.
10. ✔ `rotation_offset` is applied **once**, in `correlate.py`; `doa_log.csv` stays raw.
11. ✔ **Performance**: the first version scanned the whole log for every detection (10k detections × 86k readings ≈ 1 min, with cron runs piling up). With binary search (`bisect`): ~1 s on the Pi.
12. ✔ `doa_logger` reads every 1 s and flushes every 5 lines.

## North calibration
See the step-by-step in the README. Field observations:
- With the microphone **indoors**, calibration came out clean (180.0–180.5°), but a second source in the same room read ~307° instead of ~233°: a wall reflection. Calibrate outdoors whenever possible.
- The offset is valid only for the microphone's current position and orientation.

## Security
13. ✔ The port-8181 server serves **only `web/`** (where `dashboard.html` lives). It used to serve the whole folder, exposing `config.json` (with the token) on the local network.
14. ✔ `config.json` is `chmod 600`; the installer never overwrites it.
15. Public repo: **never** commit the real `config.json`. `.gitignore` already excludes it; commit only `config.example.json`.
16. Fine-grained token: your repository only, *Contents: Read and write* + *Metadata: Read-only*. Paste it straight into `nano`. If it ever shows up in a chat, log or `cat`, revoke it and generate a new one.

## Hardware and stability
17. A Pi 4 without a cooler reached 82 °C, with throttling and network drops. With an active cooler: 37–47 °C (56 °C under analysis). Check with `vcgencmd measure_temp` and `vcgencmd get_throttled` (`0x0` = no under-voltage).
18. **ReSpeaker dropping off USB**: `dmesg` showed repeated disconnects and the detector lost the device (`Cannot get card index for ArrayUAC10`). Probable cause: a loose cable. Diagnose with `sudo dmesg -T | grep -iE "usb.*(disconnect|new full-speed)"`. Restart recording and analysis from the detector's UI.
19. For outdoor installs with a USB extension, use a good **active** extension: an unstable USB link takes down the whole recording.

## Network
20. Some routers (e.g. Starlink's default one) can't reserve an IP. Fix the IP on the Pi itself. Example (Wi-Fi, NetworkManager; adjust profile name, address and gateway):
    ```bash
    nmcli con show                                   # find the profile name
    sudo nmcli con mod "<wifi-profile>" ipv4.method manual \
      ipv4.addresses 192.168.1.50/24 ipv4.gateway 192.168.1.1 ipv4.dns "192.168.1.1 1.1.1.1"
    sudo nmcli con up "<wifi-profile>"
    ```
    Arm an automatic undo first (`systemd-run --on-active=180 ...` back to `auto`): a mistake here kills your SSH session. `<hostname>.local` (mDNS) is a fallback.

## Detector (BirdSuite)
21. Yellow banner "the station seems to be in…": click **Didn't change**. "Update this location" rewrites the coordinates stored with detections.
22. Don't update the detector during calibration or tests: updates restart services and may change the database schema `correlate.py` reads.
23. ✔ If old `japidar-*` services exist, the installer refuses to continue, since they would fight for the ports. Remove with `systemctl disable --now` and delete the unit.

## Publishing
24. Flow: `correlate` (cron, 5 min) → `detections_com_azimute.csv` → `export_json` (cron, 15 min) → `data.json` via the GitHub API → GitHub Pages (`index.html`).
25. In the first hours the CSV only has azimuth for detections **after** `doa_logger` started (`sem_dados` before that). The map fills in over time.
26. A Pages deploy has failed once from a GitHub-side timeout. Check the *Actions* tab and push again.
27. `doa_log.csv` grows ~5 MB/day. If disk gets tight, keep only the last 48 h.

## Post-install check
```bash
systemctl is-active jidar-doa jidar-server jidar-web                  # 3x active
crontab -l | grep -c jidar                                            # 2 (1 without a token)
tail -3 ~/usb_4_mic_array/doa_log.csv                                 # a new reading every second
cd ~/usb_4_mic_array && time python3 correlate.py                     # ~1 s, "N ok"
sudo dmesg -T | grep -iE "usb.*(disconnect|new full-speed)" | tail -3 # no repeats
```
