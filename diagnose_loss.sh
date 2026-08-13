#!/usr/bin/env bash
set -euo pipefail

TARGET="192.168.10.1"
DURATION=60
OUTDIR="results/$(date +%Y%m%d_%H%M%S)"
PKT_FILTER="host $TARGET"
mkdir -p "$OUTDIR"

usage(){
  cat <<EOF
Usage: $0 [-t target] [-s seconds] [-o outdir]
Capture tcpdump et résumés tshark + mtr
EOF
}

while getopts ":t:s:o:d:h" o; do
  case "${o}" in
    t) TARGET=${OPTARG} ;;
    s) DURATION=${OPTARG} ;;
    o|d) OUTDIR=${OPTARG} ;;
    h) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done
mkdir -p "$OUTDIR"

echo "Diagnosing potential loss to $TARGET -> $OUTDIR"

CAPFILE="$OUTDIR/capture.pcap"
if command -v tcpdump >/dev/null 2>&1; then
  if sudo -n true 2>/dev/null; then
    sudo timeout "$DURATION" tcpdump -i any "$PKT_FILTER" -w "$CAPFILE" || true
  else
    echo "sudo non interactif indisponible, capture tcpdump ignorée" > "$OUTDIR/diagnose.txt"
  fi
else
  echo "tcpdump missing, skipping capture" > "$OUTDIR/diagnose.txt"
fi

# tshark summary
if command -v tshark >/dev/null 2>&1 && [ -f "$CAPFILE" ]; then
  tshark -r "$CAPFILE" -q -z io,stat,1 > "$OUTDIR/tshark_io.txt" || true
  tshark -r "$CAPFILE" -q -z conv,tcp > "$OUTDIR/tshark_conv_tcp.txt" || true
fi

if command -v mtr >/dev/null 2>&1; then
  timeout "$((DURATION + 10))" mtr -r -c "$DURATION" "$TARGET" > "$OUTDIR/mtr.txt" || true
fi

if command -v iperf3 >/dev/null 2>&1; then
  timeout 20 iperf3 -c "$TARGET" -t 10 > "$OUTDIR/iperf_test.txt" 2>&1 || true
fi

echo "Fini. Voir $OUTDIR"
