# -*- coding: utf-8 -*-
"""
jidar - export_json.py
Le detections_com_azimute.csv e faz push de data.json para o GitHub Pages.

Uso: python3 export_json.py [config.json]
Cron: */15 * * * * cd $HOME/usb_4_mic_array && python3 export_json.py
"""
import csv, json, os, sys, urllib.request, urllib.error, base64
from datetime import datetime, timedelta

def load_config(path="config.json"):
    with open(path) as f: return json.load(f)

def load_detections(path, hours):
    rows = []
    if not os.path.exists(path): return rows
    cutoff = datetime.now() - timedelta(hours=hours)
    with open(path, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            try:
                dt = datetime.fromisoformat(row["datetime"])
                if dt < cutoff: continue
                rows.append({
                    "datetime":   row["datetime"],
                    "sci_name":   row["sci_name"],
                    "com_name":   row["com_name"],
                    "name_pt":    row.get("name_pt", row["com_name"]),
                    "confidence": float(row["confidence"]),
                    "azimute":    float(row["azimute"]) if row["azimute"] else None,
                    "azimute_std":float(row["azimute_std"]) if row["azimute_std"] else None,
                    "quadrante":  row["quadrante"],
                    "qualidade":  row["qualidade"],
                })
            except: continue
    return rows

def github_push(token, repo, path, content_str, message):
    """Cria ou atualiza um arquivo no GitHub via API REST."""
    url = f"https://api.github.com/repos/{repo}/contents/{path}"
    headers = {
        "Authorization": f"Bearer {token}",
        "Accept": "application/vnd.github+json",
        "Content-Type": "application/json",
        "X-GitHub-Api-Version": "2022-11-28",
    }
    content_b64 = base64.b64encode(content_str.encode("utf-8")).decode()

    # verifica se arquivo ja existe para pegar o sha
    sha = None
    try:
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req) as r:
            existing = json.loads(r.read())
            sha = existing.get("sha")
    except urllib.error.HTTPError as e:
        if e.code != 404: raise

    payload = {"message": message, "content": content_b64}
    if sha: payload["sha"] = sha

    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=data, headers=headers, method="PUT")
    with urllib.request.urlopen(req) as r:
        return json.loads(r.read())

def main():
    cfg_path = sys.argv[1] if len(sys.argv) > 1 else "config.json"
    cfg = load_config(cfg_path)

    gh = cfg.get("github", {})
    token = gh.get("token", "")
    repo  = gh.get("repo", "")
    hours = gh.get("export_hours", 48)

    if not token or not repo:
        print("[export] github.token e github.repo nao configurados no config.json")
        sys.exit(1)

    csv_path = cfg["paths"].get("detections_csv", "./detections_com_azimute.csv")
    dets = load_detections(csv_path, hours)

    data = {
        "station":    cfg["station_name"],
        "house":      cfg["house"],
        "exported_at": datetime.now().isoformat(),
        "hours":      hours,
        "total":      len(dets),
        "ok":         sum(1 for d in dets if d["qualidade"] == "ok"),
        "detections": dets,
    }

    content = json.dumps(data, ensure_ascii=False, indent=2)
    msg = f"data: {len(dets)} deteccoes exportadas em {datetime.now().strftime('%Y-%m-%d %H:%M')}"

    print(f"[export] {len(dets)} deteccoes -> {repo}/data.json")
    result = github_push(token, repo, "data.json", content, msg)
    print(f"[export] ok — commit {result.get('commit',{}).get('sha','?')[:8]}")

if __name__ == "__main__":
    main()
