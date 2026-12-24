#!/usr/bin/env bash
# jidar - instalador para Raspberry Pi com BirdNET-Pi + ReSpeaker USB 4-Mic Array
#
# Uso (no Pi, como usuario normal, SEM sudo na frente):
#     cd jidar && bash install.sh
#
# Faz: dependencias, driver do ReSpeaker (com o fix do Python 3.11+), regra udev,
# modo WAL no birds.db, copia dos scripts, servicos systemd e cron.
# Pode ser rodado de novo sem duplicar nada. Nao sobrescreve config.json existente.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${JIDAR_DIR:-$HOME/usb_4_mic_array}"
BIRDNET_DB="${BIRDNET_DB:-$HOME/BirdSuite/config/data/birds.db}"
HTTP_PORT=8181
RUN_USER="$(id -un)"

# sobrescritos so nos testes
SUDO="${SUDO-sudo}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"
UDEV_DIR="${UDEV_DIR:-/etc/udev/rules.d}"
PIP="${PIP:-python3 -m pip}"

step() { printf '\n==> %s\n' "$*"; }
warn() { printf '    ! %s\n' "$*"; }

if [ "$(id -u)" -eq 0 ]; then
  echo "Rode como usuario normal (sem sudo). O script pede sudo so onde precisa." >&2
  exit 1
fi

# --- pre-checagem: instalacao antiga com outro nome de servico ----------------
OLD=""
for s in japidar-doa japidar-server japidar-web; do
  [ -f "$SYSTEMD_DIR/$s.service" ] && OLD="$OLD $s"
done
if [ -n "$OLD" ]; then
  echo "Encontrei servicos de uma instalacao antiga:$OLD" >&2
  echo "Eles disputariam as mesmas portas. Remova antes de continuar:" >&2
  echo "  sudo systemctl disable --now$OLD" >&2
  echo "  sudo rm$(for s in $OLD; do printf ' %s/%s.service' "$SYSTEMD_DIR" "$s"; done)" >&2
  exit 1
fi

# --- 1. dependencias de sistema ------------------------------------------------
step "Dependencias de sistema (git, sqlite3, pip)"
$SUDO apt-get install -y git sqlite3 python3-pip

# --- 2. driver do ReSpeaker ----------------------------------------------------
step "Driver do ReSpeaker em $INSTALL_DIR"
if [ ! -f "$INSTALL_DIR/tuning.py" ]; then
  if [ -d "$INSTALL_DIR" ] && [ -n "$(ls -A "$INSTALL_DIR" 2>/dev/null)" ]; then
    echo "$INSTALL_DIR existe, nao esta vazio e nao tem tuning.py. Mova ou apague e rode de novo." >&2
    exit 1
  fi
  git clone https://github.com/respeaker/usb_4_mic_array.git "$INSTALL_DIR"
fi
# fix Python 3.11+: array.tostring() foi removido
sed -i 's/\.tostring()/.tobytes()/g' "$INSTALL_DIR/tuning.py"

# --- 3. bibliotecas Python -----------------------------------------------------
step "Bibliotecas Python (pyusb, websockets)"
$PIP install pyusb websockets --break-system-packages

# --- 4. permissao USB ----------------------------------------------------------
step "Regra udev do ReSpeaker"
echo 'SUBSYSTEM=="usb", ATTRS{idVendor}=="2886", ATTRS{idProduct}=="0018", MODE="0666"' \
  | $SUDO tee "$UDEV_DIR/99-respeaker.rules" >/dev/null
$SUDO udevadm control --reload-rules
$SUDO udevadm trigger
if ! lsusb 2>/dev/null | grep -qi "2886:0018"; then
  warn "ReSpeaker (2886:0018) nao apareceu no lsusb. Confira o cabo USB."
else
  warn "Se o logger acusar 'Access denied', desconecte e reconecte o cabo USB do ReSpeaker."
fi

# --- 5. WAL no banco do BirdNET-Pi ---------------------------------------------
step "Modo WAL no banco do BirdNET-Pi"
if [ -f "$BIRDNET_DB" ]; then
  sqlite3 "$BIRDNET_DB" "PRAGMA journal_mode=WAL;"
else
  warn "Nao achei $BIRDNET_DB. Rode depois: sqlite3 <caminho>/birds.db \"PRAGMA journal_mode=WAL;\""
  warn "Se o caminho for outro, ajuste db_path no config.json."
fi

# --- 6. arquivos do jidar ------------------------------------------------------
step "Copiando scripts"
for f in doa_logger.py correlate.py dashboard_server.py export_json.py; do
  install -m 755 "$SRC/$f" "$INSTALL_DIR/$f"
done
# o servidor HTTP serve SO esta pasta; config.json (com o token) fica fora dela
mkdir -p "$INSTALL_DIR/web"
install -m 644 "$SRC/dashboard.html" "$INSTALL_DIR/web/dashboard.html"

if [ -f "$INSTALL_DIR/config.json" ]; then
  warn "config.json ja existe: mantido como esta."
else
  sed "s|__HOME__|$HOME|g" "$SRC/config.example.json" > "$INSTALL_DIR/config.json"
  chmod 600 "$INSTALL_DIR/config.json"
  echo "    config.json criado a partir do exemplo."
fi

# --- 7. servicos systemd -------------------------------------------------------
step "Servicos systemd (jidar-doa, jidar-server, jidar-web)"
unit() {  # unit <nome> <descricao> <after> <workdir> <execstart> <restartsec>
  $SUDO tee "$SYSTEMD_DIR/$1.service" >/dev/null <<EOF
[Unit]
Description=$2
After=$3

[Service]
Type=simple
User=$RUN_USER
WorkingDirectory=$4
ExecStart=$5
Restart=on-failure
RestartSec=$6

[Install]
WantedBy=multi-user.target
EOF
}
unit jidar-doa    "jidar DOA logger"                 "network.target sound.target"           "$INSTALL_DIR"     "/usr/bin/python3 $INSTALL_DIR/doa_logger.py"       10
unit jidar-server "jidar dashboard WebSocket server" "network.target jidar-doa.service"      "$INSTALL_DIR"     "/usr/bin/python3 $INSTALL_DIR/dashboard_server.py" 5
unit jidar-web    "jidar HTTP server (dashboard)"    "network.target jidar-server.service"   "$INSTALL_DIR/web" "/usr/bin/python3 -m http.server $HTTP_PORT"       5
$SUDO systemctl daemon-reload
$SUDO systemctl enable --now jidar-doa jidar-server jidar-web

# --- 8. cron -------------------------------------------------------------------
step "Cron"
CRON_TMP="$(mktemp)"
crontab -l 2>/dev/null | grep -v '# jidar-' > "$CRON_TMP" || true
echo "*/5 * * * * cd $INSTALL_DIR && nice -n 19 python3 correlate.py >> $INSTALL_DIR/correlate.log 2>&1 # jidar-correlate" >> "$CRON_TMP"
if grep -q 'SEU_TOKEN_AQUI' "$INSTALL_DIR/config.json"; then
  warn "Token do GitHub ainda nao configurado: export_json.py NAO foi agendado."
  warn "Depois de colocar o token no config.json, adicione ao crontab:"
  warn "*/15 * * * * cd $INSTALL_DIR && nice -n 19 python3 export_json.py >> $INSTALL_DIR/export.log 2>&1 # jidar-export"
else
  echo "*/15 * * * * cd $INSTALL_DIR && nice -n 19 python3 export_json.py >> $INSTALL_DIR/export.log 2>&1 # jidar-export" >> "$CRON_TMP"
fi
crontab "$CRON_TMP"
rm -f "$CRON_TMP"

# --- resumo --------------------------------------------------------------------
IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
cat <<EOF

Pronto.

  Dashboard local : http://${IP:-<ip-do-pi>}:$HTTP_PORT/dashboard.html
  Config          : $INSTALL_DIR/config.json
  Status          : systemctl status jidar-doa jidar-server jidar-web
  Logs            : journalctl -u jidar-doa -f

Falta fazer a mao:
  1. rotation_offset no config.json  ->  offset = 180 - azimute_lido_com_som_ao_Sul
  2. token do GitHub (campo github.token) se quiser publicar o mapa
  3. cooler ativo no Pi  ->  vcgencmd measure_temp
  4. IP fixo no Pi (DHCP pode mudar o endereco e derrubar o acesso)
EOF
