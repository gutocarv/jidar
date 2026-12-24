# jidar

[🇧🇷 Português](README.md) · **🇬🇧 English** · [🇪🇸 Español](README.es.md)

**Real-time map of birds' acoustic territories.**
A species detector (BirdNET) tells you *who* is singing; a 4-channel microphone (ReSpeaker) tells you *from where*. jidar joins the two and draws every song on a north-oriented polar map around the house.

🗺️ **Live map (Serra do Japi station, Brazil):** https://gutocarv.github.io/jidar/

<!-- optional: add a screenshot here, e.g. docs/map.png -->

---

## What it does

- Logs the sound's direction of arrival (DOA) once per second.
- Matches each species detection with the direction measured at the same moment (±3 s window).
- Shows it on a local real-time dashboard (home network) and publishes a public map refreshed every 15 min, with no server: the Pi writes a `data.json` to GitHub and GitHub Pages serves the page.

**The public map** (`index.html`, a single file, no build step):

- **additive** species filter (search, "most active", taxonomic groups);
- draggable **time window** on a timeline, either a period or "same time of day, all days";
- zoom and pan (wheel, drag, pinch on phones), scale bar;
- colours by taxonomic group; side panel with a photo (Wikipedia).

## How it works

```
detector (BirdSuite / BirdNET-Pi) → birds.db ──┐
ReSpeaker → doa_logger.py → doa_log.csv ───────┤
                                               ▼
                       correlate.py (cron, 5 min) → detections_com_azimute.csv
                                               │
              ┌────────────────────────────────┴───────────────┐
              ▼                                                ▼
 dashboard_server.py (WebSocket) → dashboard.html      export_json.py (cron, 15 min)
        local dashboard, real time                      → data.json on GitHub → Pages → index.html
```

`rotation_offset` (the North calibration) is applied **once**, in `correlate.py`; the raw microphone log is never altered.

## Requirements

- Raspberry Pi 4 or 5 (**active cooler**: without one it hit 82 °C and dropped off the network), Raspberry Pi OS with Python 3.11+.
- A detector that writes to a SQLite `birds.db`: BirdSuite or BirdNET-Pi.
- [ReSpeaker USB 4-Mic Array](https://wiki.seeedstudio.com/ReSpeaker-USB-Mic-Array/) (USB `2886:0018`).
- A GitHub account (for the public map; optional).

## Install (on the Pi)

```bash
git clone https://github.com/YOUR_USER/jidar.git
cd jidar/station
bash install.sh          # as a normal user, NOT prefixed with sudo
```

No git on the Pi? Run `bash tools/make-kit.sh` on your computer to build `jidar-kit.tar.gz`; `scp` it over, `tar xzf`, and run `install.sh` inside the folder.

The installer is idempotent: it installs dependencies, the ReSpeaker driver (with the Python 3.11+ fix), the udev rule, SQLite WAL mode, three systemd services (`jidar-doa`, `jidar-server`, `jidar-web`) and two cron jobs. It never overwrites an existing `config.json`.

If your database is not at `~/BirdSuite/config/data/birds.db`, run `BIRDNET_DB=/path/birds.db bash install.sh` and set `db_path` in `config.json`.

### 1. Calibrate North

The ReSpeaker doesn't know where North is; you tell it once.

1. Play a known bird call from a speaker placed **due South** of the microphone, in a straight line, loud, with no other strong sources.
2. Run `python3 correlate.py` and read the azimuth assigned to those detections:
   `awk -F, '$1 ~ /HH:MM/ && $4 == "NAME" {print $1, $6}' detections_com_azimute.csv`
3. `rotation_offset = 180 − measured_azimuth`. Put it in `config.json` and run `correlate.py` again: it should now read ~180°.
4. Check it from the East (should read ~90°). If you move or rotate the microphone, redo it.

### 2. Publish the map (optional)

1. *Fork* this repository and enable **Settings → Pages → Deploy from branch → main / (root)**.
2. Create a *fine-grained* token: your repository only, **Contents: Read and write** + Metadata: Read-only.
3. On the Pi: `nano ~/usb_4_mic_array/config.json` and fill in `github.token` and `github.repo` (`your_user/jidar`). **Paste the token only there**: never in chat, email or a commit.
4. Run `bash install.sh` again: it schedules the export (`export_json.py`, every 15 min).
5. In ~2 min the map is live at `https://YOUR_USER.github.io/jidar/`.

> ⚠️ **Privacy.** The published `data.json` holds species, times and directions, plus the house dimensions; it does **not** hold coordinates. Even so, the set of detections reveals routines and roughly where the station is. Decide whether that may be public.

## Repository layout

| Path | Contents |
|---|---|
| `index.html` | Public map (single page, reads `data.json`). |
| `data.json` | Written by the station. **Do not edit.** |
| `station/` | Everything that runs on the Pi: `install.sh`, `doa_logger.py`, `correlate.py`, `dashboard_server.py`, `dashboard.html`, `export_json.py`, `config.example.json`. |
| `docs/` | Field notes (real problems and fixes), PT and EN. |
| `tools/make-kit.sh` | Packs `station/` into `jidar-kit.tar.gz`. |

## `data.json` format

```json
{
  "station": "name", "house": {"width_m": 12, "height_m": 9, "axis": "NS"},
  "exported_at": "2026-12-24T07:30:02", "hours": 48, "total": 10849, "ok": 7827,
  "detections": [{
    "datetime": "2026-12-24 07:12:41", "sci_name": "Pitangus sulphuratus",
    "name_pt": "Bem-te-vi", "confidence": 0.91,
    "azimute": 180.2, "azimute_std": 1.4, "quadrante": "S", "qualidade": "ok"
  }]
}
```

`qualidade` (quality): `ok`, `azimute_disperso` (scattered azimuth), `baixa_atividade` (low activity) or `sem_dados` (no data). The map draws only `ok`. Field names are in Portuguese for historical reasons.

`house`: for historical reasons `width_m` is the **North–South** dimension and `height_m` the **East–West** one (currently 12 and 9).

## Known limitations

- Direction, not position: a dot means "it came from that direction", not "it was X metres away". Distance needs two or more stations.
- Reflections off walls bias the azimuth indoors; the microphone belongs outdoors.
- The offset is valid only for the position and orientation where it was calibrated.

More detail and the log of real-world problems in [`docs/FIELD_NOTES.md`](docs/FIELD_NOTES.md).

## Roadmap

Outdoor microphone (4 m active USB extension, IP67 case) · second ReSpeaker for elevation · multiple stations on one map · angular heatmap.

## Credits

[BirdNET](https://birdnet.cornell.edu/) (Cornell Lab of Ornithology / TU Chemnitz) · BirdNET-Pi · BirdSuite · [Seeed/ReSpeaker `usb_4_mic_array`](https://github.com/respeaker/usb_4_mic_array) (DOA driver) · Wikipedia thumbnails.

## License

MIT. See [`LICENSE`](LICENSE). A project by **Guto Carvalho**, Serra do Japi, Brazil.
