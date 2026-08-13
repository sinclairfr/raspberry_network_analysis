#!/usr/bin/env bash
set -euo pipefail

TARGET="192.168.10.1"
COUNT=10
IPERF_TIME=10
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-c ping_count] [-T iperf_time] [-s duration] [-d outdir]
Des tests utiles pour tunnels VPN (MTU, ping, mtr, iperf3)
EOF
}

while getopts ":t:c:T:s:d:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    c) COUNT=${OPTARG} ;;
    T) IPERF_TIME=${OPTARG} ;;
    s) COUNT=${OPTARG}; IPERF_TIME=${OPTARG} ;;
    d) OUTDIR=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

echo "VPN tests vers $TARGET -> $OUTDIR"

echo "# Ping long-run ($COUNT)" > "$OUTDIR/ping_long.txt"
timeout "$((COUNT + 5))" ping -c "$COUNT" -W 2 "$TARGET" >> "$OUTDIR/ping_long.txt" 2>&1 || true

# MTU test
echo "# MTU tests" > "$OUTDIR/mtu.txt"
for SIZE in 1472 1400 1200 900; do
  echo "ping -M do -s $SIZE -c 3 $TARGET" >> "$OUTDIR/mtu.txt"
  timeout 10 ping -M do -s "$SIZE" -c 3 -W 2 "$TARGET" >> "$OUTDIR/mtu.txt" 2>&1 || true
done

if command -v iperf3 >/dev/null 2>&1; then
  echo "# iperf3" > "$OUTDIR/iperf3.txt"
  timeout "$((IPERF_TIME + 10))" iperf3 -c "$TARGET" -t "$IPERF_TIME" >> "$OUTDIR/iperf3.txt" 2>&1 || echo "iperf3 failed or timed out" >> "$OUTDIR/iperf3.txt"
fi

# long-run mtr if available
if command -v mtr >/dev/null 2>&1; then
  timeout "$((COUNT + 10))" mtr -r -c "$COUNT" "$TARGET" > "$OUTDIR/mtr.txt" 2>&1 || true
fi

echo "Terminé. Voir $OUTDIR"
