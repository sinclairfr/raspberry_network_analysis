#!/usr/bin/env bash
set -euo pipefail

TARGET="192.168.10.1"
DURATION=10
COUNT=10
IPERF_TIME=10
PARALLELS=4
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-d duration] [-c ping_count] [-T iperf_time] [-P parallels] [-o outdir]
Defaults: target=$TARGET
EOF
}

while getopts ":t:c:T:P:o:d:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    c) COUNT=${OPTARG} ;;
    d) DURATION=${OPTARG}; COUNT=${OPTARG}; IPERF_TIME=${OPTARG} ;;
    T) IPERF_TIME=${OPTARG} ;;
    P) PARALLELS=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

echo "Inter-VLAN tests vers $TARGET -> $OUTDIR"

echo "# Ping ($COUNT)" > "$OUTDIR/ping.txt"
timeout "$((DURATION + 5))" ping -c "$COUNT" -W 2 "$TARGET" >> "$OUTDIR/ping.txt" 2>&1 || true

echo "# MTR (report)" > "$OUTDIR/mtr.txt"
if command -v mtr >/dev/null 2>&1; then
  timeout "$((DURATION + 10))" mtr -r -c "$COUNT" "$TARGET" >> "$OUTDIR/mtr.txt" 2>&1 || true
else
  echo "mtr non installé" >> "$OUTDIR/mtr.txt"
fi

# iperf3: requires iperf3 server running sur l'autre côté
if command -v iperf3 >/dev/null 2>&1; then
  echo "# iperf3 ($IPERF_TIME s, $PARALLELS streams)" > "$OUTDIR/iperf3_client.txt"
  timeout "$((IPERF_TIME + 10))" iperf3 -c "$TARGET" -P "$PARALLELS" -t "$IPERF_TIME" >> "$OUTDIR/iperf3_client.txt" 2>&1 || echo "iperf3 failed, timed out, or server not listening" >> "$OUTDIR/iperf3_client.txt"
else
  echo "iperf3 non installé — sauter iperf3" >> "$OUTDIR/iperf3_client.txt"
fi

echo "Fini. Voir $OUTDIR"
