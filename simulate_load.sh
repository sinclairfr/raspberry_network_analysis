#!/usr/bin/env bash
set -euo pipefail

TARGET="192.168.10.1"
PARALLELS=20
TIME=120
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
NETEM_ACTION=""
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-P parallels] [-T time] [-d outdir] [-n netem]
-netem examples: "delay 50ms"  or "loss 1%"
Example: $0 -t 10.0.0.2 -P 50 -T 60 -n "loss 1%"
EOF
}

while getopts ":t:P:T:d:n:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    P) PARALLELS=${OPTARG} ;;
    T) TIME=${OPTARG} ;;
    d) OUTDIR=${OPTARG} ;;
    n) NETEM_ACTION=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

echo "Simulate load -> $OUTDIR"

echo "# iperf3: $PARALLELS streams for $TIME s" > "$OUTDIR/iperf3.txt"
if command -v iperf3 >/dev/null 2>&1; then
  iperf3 -c "$TARGET" -P "$PARALLELS" -t "$TIME" >> "$OUTDIR/iperf3.txt" 2>&1 || true
else
  echo "iperf3 non installé" >> "$OUTDIR/iperf3.txt"
fi

if [[ -n "$NETEM_ACTION" ]]; then
  IFACE="eth0"
  echo "Applying netem: $NETEM_ACTION on $IFACE for testing (requires sudo)" > "$OUTDIR/netem.txt"
  sudo tc qdisc add dev "$IFACE" root netem $NETEM_ACTION || true
  sleep "$TIME"
  sudo tc qdisc del dev "$IFACE" root netem || true
fi

echo "Terminé. Voir $OUTDIR"