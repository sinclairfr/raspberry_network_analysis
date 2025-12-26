#!/usr/bin/env bash
set -euo pipefail

TARGET="192.168.10.1"
COUNT=100
IPERF_TIME=30
PARALLELS=4
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-c ping_count] [-T iperf_time] [-P parallels] [-d outdir]
Defaults: target=$TARGET
EOF
}

while getopts ":t:c:T:P:d:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    c) COUNT=${OPTARG} ;;
    T) IPERF_TIME=${OPTARG} ;;
    P) PARALLELS=${OPTARG} ;;
    d) OUTDIR=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

echo "Inter-VLAN tests vers $TARGET -> $OUTDIR"

echo "# Ping ($COUNT)" > "$OUTDIR/ping.txt"
ping -c "$COUNT" "$TARGET" >> "$OUTDIR/ping.txt" 2>&1 || true

echo "# MTR (report)" > "$OUTDIR/mtr.txt"
mtr -r -c "$COUNT" "$TARGET" >> "$OUTDIR/mtr.txt" 2>&1 || true

# iperf3: requires iperf3 server running sur l'autre côté
if command -v iperf3 >/dev/null 2>&1; then
  echo "# iperf3 ($IPERF_TIME s, $PARALLELS streams)" > "$OUTDIR/iperf3_client.txt"
  iperf3 -c "$TARGET" -P "$PARALLELS" -t "$IPERF_TIME" >> "$OUTDIR/iperf3_client.txt" 2>&1 || echo "iperf3 failed or server not listening"
else
  echo "iperf3 non installé — sauter iperf3" >> "$OUTDIR/iperf3_client.txt"
fi

echo "Fini. Voir $OUTDIR"