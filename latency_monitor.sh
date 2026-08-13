#!/bin/bash
# latency_monitor.sh - Détection de latences suspectes en continu

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Configuration par défaut
TARGETS=("8.8.8.8" "1.1.1.1" "192.168.1.1")
INTERVAL=5
THRESHOLD_WARNING=50     # ms
THRESHOLD_CRITICAL=100   # ms
THRESHOLD_JITTER=30      # ms
DURATION=0               # 0 = infini
RESULTS_DIR="results"
LOG_FILE=""
ALERT_FILE=""

usage() {
    local exit_code="${1:-1}"
    cat << EOF
Usage: $0 [OPTIONS]

Monitore la latence réseau en continu et détecte les anomalies

Options:
  -t TARGETS      Cibles séparées par des virgules (défaut: 8.8.8.8,1.1.1.1,192.168.1.1)
  -i INTERVAL     Intervalle entre les pings en secondes (défaut: 5)
  -w WARNING      Seuil d'alerte warning en ms (défaut: 50)
  -c CRITICAL     Seuil d'alerte critique en ms (défaut: 100)
  -j JITTER       Seuil de jitter en ms (défaut: 30)
  -d DURATION     Durée du monitoring en secondes (0 = infini, défaut: 0)
  -o DIR          Répertoire de sortie (défaut: results)
  -v              Mode verbose (le suivi est déjà affiché ligne par ligne)
  -h              Afficher cette aide

Exemples:
  $0                                    # Monitoring continu avec config par défaut
  $0 -t 192.168.10.1,192.168.20.1      # Surveiller 2 cibles spécifiques
  $0 -i 1 -w 30 -c 80 -d 300           # Test 5 min, intervalle 1s, seuils personnalisés
EOF
    exit "$exit_code"
}

# Parse arguments
while getopts "t:i:w:c:j:d:o:vh" opt; do
    case $opt in
        t) IFS=',' read -ra TARGETS <<< "$OPTARG" ;;
        i) INTERVAL="$OPTARG" ;;
        w) THRESHOLD_WARNING="$OPTARG" ;;
        c) THRESHOLD_CRITICAL="$OPTARG" ;;
        j) THRESHOLD_JITTER="$OPTARG" ;;
        d) DURATION="$OPTARG" ;;
        o) RESULTS_DIR="$OPTARG" ;;
        v) VERBOSE=true ;;  # ce moniteur affiche déjà chaque ping en direct
        h) usage 0 ;;
        *) usage ;;
    esac
done

# Vérifier ping
if ! command -v ping &> /dev/null; then
    echo -e "${RED}ping n'est pas installé${NC}"
    exit 1
fi

# Créer le répertoire de résultats
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
RESULTS_SUBDIR="${RESULTS_DIR}/${TIMESTAMP}_latency_monitor"
mkdir -p "$RESULTS_SUBDIR"
LOG_FILE="${RESULTS_SUBDIR}/latency_monitor.log"
ALERT_FILE="${RESULTS_SUBDIR}/alerts.log"
STATS_FILE="${RESULTS_SUBDIR}/stats.csv"

# Initialiser le fichier de stats CSV
echo "timestamp,target,rtt_ms,status,jitter_ms" > "$STATS_FILE"

# Dictionnaire pour stocker les dernières valeurs RTT
declare -A LAST_RTT

echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}    Monitoring de Latence Réseau${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "${GREEN}Configuration:${NC}"
echo "  Cibles:           ${TARGETS[*]}"
echo "  Intervalle:       ${INTERVAL}s"
echo "  Seuil warning:    ${THRESHOLD_WARNING}ms"
echo "  Seuil critical:   ${THRESHOLD_CRITICAL}ms"
echo "  Seuil jitter:     ${THRESHOLD_JITTER}ms"
if [ "$DURATION" -gt 0 ]; then
    echo "  Durée:            ${DURATION}s"
else
    echo "  Durée:            Infini (Ctrl+C pour arrêter)"
fi
echo "  Résultats:        $RESULTS_SUBDIR"
echo ""
echo -e "${YELLOW}Légende:${NC}"
echo -e "  ${GREEN}●${NC} OK         - Latence normale"
echo -e "  ${YELLOW}●${NC} WARNING    - Latence élevée (>${THRESHOLD_WARNING}ms)"
echo -e "  ${RED}●${NC} CRITICAL   - Latence critique (>${THRESHOLD_CRITICAL}ms)"
echo -e "  ${MAGENTA}●${NC} JITTER     - Variation importante (>${THRESHOLD_JITTER}ms)"
echo -e "  ${RED}✗${NC} TIMEOUT    - Pas de réponse"
echo ""
echo "Démarrage du monitoring..."
echo ""

# Fonction pour pinger une cible
ping_target() {
    local target=$1
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    local timestamp_epoch=$(date +%s)

    # Ping avec timeout de 2 secondes
    local ping_output
    if ping_output=$(ping -c 1 -W 2 "$target" 2>&1); then
        # Extraire le RTT
        local rtt=$(echo "$ping_output" | grep -oP 'time=\K[0-9.]+' | head -1)

        if [ -n "$rtt" ]; then
            # Calculer le jitter si on a une valeur précédente
            local jitter=0
            local jitter_str=""
            if [ -n "${LAST_RTT[$target]:-}" ]; then
                jitter=$(echo "$rtt - ${LAST_RTT[$target]}" | bc | sed 's/-//')
                jitter_str=" (jitter: ${jitter}ms)"
            fi
            LAST_RTT[$target]=$rtt

            # Déterminer le statut
            local status="OK"
            local color=$GREEN
            local symbol="●"

            if (( $(echo "$jitter > $THRESHOLD_JITTER" | bc -l) )); then
                status="JITTER"
                color=$MAGENTA
            fi

            if (( $(echo "$rtt > $THRESHOLD_WARNING" | bc -l) )); then
                status="WARNING"
                color=$YELLOW
            fi

            if (( $(echo "$rtt > $THRESHOLD_CRITICAL" | bc -l) )); then
                status="CRITICAL"
                color=$RED
            fi

            # Afficher dans le terminal
            printf "[%s] ${color}%s${NC} %-15s RTT: %6.2f ms %s\n" \
                "$timestamp" "$symbol" "$target" "$rtt" "$jitter_str"

            # Logger
            echo "[$timestamp] [$status] $target RTT: ${rtt}ms${jitter_str}" >> "$LOG_FILE"

            # Sauvegarder dans le CSV
            echo "$timestamp_epoch,$target,$rtt,$status,$jitter" >> "$STATS_FILE"

            # Alertes
            if [ "$status" != "OK" ]; then
                echo "[$timestamp] [ALERT] [$status] $target RTT: ${rtt}ms${jitter_str}" >> "$ALERT_FILE"

                # Notification visuelle
                if [ "$status" = "CRITICAL" ]; then
                    echo -e "${RED}!!! ALERTE CRITIQUE: $target à ${rtt}ms !!!${NC}"
                fi
            fi
        fi
    else
        # Timeout
        printf "[%s] ${RED}✗${NC} %-15s TIMEOUT\n" "$timestamp" "$target"
        echo "[$timestamp] [TIMEOUT] $target - Pas de réponse" >> "$LOG_FILE"
        echo "[$timestamp] [ALERT] [TIMEOUT] $target - Pas de réponse" >> "$ALERT_FILE"
        echo "$timestamp_epoch,$target,-1,TIMEOUT,0" >> "$STATS_FILE"
    fi
}

# Fonction de nettoyage à la sortie
cleanup() {
    echo ""
    echo -e "${YELLOW}Arrêt du monitoring...${NC}"
    generate_summary
    exit 0
}

# Fonction pour générer un résumé
generate_summary() {
    local summary_file="${RESULTS_SUBDIR}/summary.txt"

    {
        echo "═══════════════════════════════════════════════════════"
        echo "Résumé du Monitoring de Latence"
        echo "═══════════════════════════════════════════════════════"
        echo ""
        echo "Période: $(head -2 "$STATS_FILE" | tail -1 | cut -d, -f1 | xargs -I {} date -d @{}) - $(tail -1 "$STATS_FILE" | cut -d, -f1 | xargs -I {} date -d @{})"
        echo "Durée totale: $(($(tail -1 "$STATS_FILE" | cut -d, -f1) - $(head -2 "$STATS_FILE" | tail -1 | cut -d, -f1)))s"
        echo ""
        echo "Statistiques par cible:"
        echo ""

        for target in "${TARGETS[@]}"; do
            echo "  $target:"

            # Extraire les données pour cette cible (ignorer les timeouts)
            local target_data=$(grep ",$target," "$STATS_FILE" | grep -v ",-1," || true)

            if [ -n "$target_data" ]; then
                local count=$(echo "$target_data" | wc -l)
                local min=$(echo "$target_data" | cut -d, -f3 | sort -n | head -1)
                local max=$(echo "$target_data" | cut -d, -f3 | sort -n | tail -1)
                local avg=$(echo "$target_data" | cut -d, -f3 | awk '{sum+=$1} END {printf "%.2f", sum/NR}')

                local ok_count=$(grep ",$target,.*,OK," "$STATS_FILE" | wc -l)
                local warning_count=$(grep ",$target,.*,WARNING," "$STATS_FILE" | wc -l)
                local critical_count=$(grep ",$target,.*,CRITICAL," "$STATS_FILE" | wc -l)
                local jitter_count=$(grep ",$target,.*,JITTER," "$STATS_FILE" | wc -l)
                local timeout_count=$(grep ",$target,.*,TIMEOUT," "$STATS_FILE" | wc -l)

                echo "    Mesures:      $count"
                echo "    RTT min:      ${min}ms"
                echo "    RTT max:      ${max}ms"
                echo "    RTT moyen:    ${avg}ms"
                echo "    OK:           $ok_count"
                echo "    Warning:      $warning_count"
                echo "    Critical:     $critical_count"
                echo "    Jitter:       $jitter_count"
                echo "    Timeout:      $timeout_count"
            else
                echo "    Aucune donnée valide"
            fi
            echo ""
        done

        if [ -f "$ALERT_FILE" ]; then
            local alert_count=$(wc -l < "$ALERT_FILE")
            echo "Total des alertes: $alert_count"
            if [ "$alert_count" -gt 0 ]; then
                echo ""
                echo "Dernières alertes:"
                tail -10 "$ALERT_FILE" | sed 's/^/  /'
            fi
        fi

        echo ""
        echo "Fichiers générés:"
        ls -lh "$RESULTS_SUBDIR" | tail -n +2 | awk '{print "  " $9 " (" $5 ")"}'

    } | tee "$summary_file"
}

# Intercepter Ctrl+C
trap cleanup SIGINT SIGTERM

# Boucle principale
START_TIME=$(date +%s)
iteration=0

while true; do
    # Vérifier la durée si non infinie
    if [ "$DURATION" -gt 0 ]; then
        CURRENT_TIME=$(date +%s)
        ELAPSED=$((CURRENT_TIME - START_TIME))
        if [ "$ELAPSED" -ge "$DURATION" ]; then
            echo ""
            echo -e "${GREEN}Durée atteinte ($DURATION secondes)${NC}"
            generate_summary
            exit 0
        fi
    fi

    # Pinger toutes les cibles
    for target in "${TARGETS[@]}"; do
        ping_target "$target"
    done

    iteration=$((iteration + 1))

    # Afficher une ligne de séparation toutes les 10 itérations
    if [ $((iteration % 10)) -eq 0 ]; then
        echo ""
    fi

    # Attendre avant la prochaine itération
    sleep "$INTERVAL"
done
