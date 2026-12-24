"""
Logger simples de DOA - teste de convivencia com BirdNET-Pi
Le azimute do ReSpeaker e grava em CSV local, sem WebSocket, sem visualizacao.

Objetivo: confirmar que este script roda ao mesmo tempo que o BirdNET-Pi
no mesmo Pi/ReSpeaker sem erro de dispositivo ocupado e sem degradar
a performance de nenhum dos dois.

Uso:
    python3 doa_logger.py

Para parar: Ctrl+C
Gera/agrega em: doa_log.csv (timestamp_iso, timestamp_unix, azimute, is_voice)
"""

import csv
import os
import sys
import time
import signal
from datetime import datetime

import usb.core

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "usb_4_mic_array"))
from tuning import Tuning  # noqa: E402

VENDOR_ID = 0x2886
PRODUCT_ID = 0x0018

POLL_INTERVAL = 1.0  # segundos
LOG_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "doa_log.csv")

running = True


def handle_sigint(sig, frame):
    global running
    running = False


def find_respeaker():
    dev = usb.core.find(idVendor=VENDOR_ID, idProduct=PRODUCT_ID)
    if dev is None:
        raise RuntimeError("ReSpeaker nao encontrado. Verifique a conexao USB.")
    return Tuning(dev)


def ensure_header(path):
    new_file = not os.path.exists(path)
    f = open(path, "a", newline="")
    writer = csv.writer(f)
    if new_file:
        writer.writerow(["timestamp_iso", "timestamp_unix", "azimute", "is_voice"])
        f.flush()
    return f, writer


def main():
    signal.signal(signal.SIGINT, handle_sigint)

    mic = find_respeaker()
    print(f"[doa_logger] ReSpeaker conectado. Gravando em {LOG_FILE}")
    print("[doa_logger] Rode o BirdNET-Pi em paralelo agora. Ctrl+C para parar.")

    f, writer = ensure_header(LOG_FILE)
    count = 0
    t_start = time.time()

    try:
        while running:
            try:
                is_voice = mic.is_voice()
                angle = mic.direction
                now = time.time()
                writer.writerow([
                    datetime.fromtimestamp(now).isoformat(),
                    f"{now:.3f}",
                    angle,
                    int(is_voice),
                ])
                count += 1
                if count % 5 == 0:  # flush periodico, nao a cada linha
                    f.flush()
                    elapsed = now - t_start
                    print(f"[doa_logger] {count} leituras em {elapsed:.0f}s "
                          f"(~{count/elapsed:.1f} leituras/s) — ultimo azimute: {angle}")
            except Exception as e:
                print(f"[doa_logger] erro de leitura: {e}")
                time.sleep(1)

            time.sleep(POLL_INTERVAL)
    finally:
        f.flush()
        f.close()
        print(f"\n[doa_logger] encerrado. {count} leituras gravadas em {LOG_FILE}")


if __name__ == "__main__":
    main()
