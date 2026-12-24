#!/usr/bin/env bash
# Gera jidar-kit.tar.gz (so a pasta station/) para copiar a um Pi sem git.
# Builds jidar-kit.tar.gz (station/ only) to copy to a Pi without git.
set -euo pipefail
cd "$(dirname "$0")/.."
tar czf jidar-kit.tar.gz --transform 's#^station#jidar#' station
echo "ok: jidar-kit.tar.gz  ->  scp jidar-kit.tar.gz pi@<ip>:~ ; tar xzf jidar-kit.tar.gz && cd jidar && bash install.sh"
