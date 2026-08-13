#!/usr/bin/env bash
set -euo pipefail

# Compare interfaces by binding iperf3 client to a local source IP
TARGET="192.168.10.1"
IFACES=(eth0 wlan0)
IPERF_TIME=30
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-i iface1,iface2] [-T iperf_time] [-o outdir]
Example: $0 -t 10.0.0.2 -i eth0,eth1
Note: iperf3 server must écouter la target
EOF
}

while getopts ":t:i:T:o:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    i) IFS=',' read -r -a IFACES <<< "${OPTARG}" ;;
    T) IPERF_TIME=${OPTARG} ;;
    o) OUTDIR=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

for IF in "${IFACES[@]}"; do
  echo "--- Interface: $IF ---"
  # determine local IP for interface
  LOCAL_IP=$(ip -4 addr show dev "$IF" | grep -oP '(?<=inet\s)\d+(?:\.\d+){3}' | head -n1 || true)
  echo "Local IP: $LOCAL_IP" > "$OUTDIR/$IF.txt"
  ethtool "$IF" >> "$OUTDIR/$IF.txt" 2>&1 || true
  if [[ -n "$LOCAL_IP" ]] && command -v iperf3 >/dev/null 2>&1; then
    echo "Running iperf3 from $LOCAL_IP to $TARGET..." >> "$OUTDIR/$IF.txt"
    iperf3 -c "$TARGET" -B "$LOCAL_IP" -t "$IPERF_TIME" >> "$OUTDIR/$IF.txt" 2>&1 || echo "iperf3 failed for $IF" >> "$OUTDIR/$IF.txt"
  else
    echo "Skipping iperf3 (no IP bound to $IF or iperf3 manquant)" >> "$OUTDIR/$IF.txt"
  fi
done

echo "Terminé. Résultats: $OUTDIR"