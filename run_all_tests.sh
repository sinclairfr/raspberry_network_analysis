#!/bin/bash
# run_all_tests.sh - Script maître pour orchestrer tous les tests réseau

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib_common.sh
source "$SCRIPT_DIR/lib_common.sh"

# Configuration par défaut
VLAN_TARGET="192.168.10.1"
VPN_INTERFACE=""
IPERF_SERVER=""
DURATION=10
SCAN_NETWORK=""
RESULTS_DIR="results"
RUN_MODE="interactive"
VERBOSE=false

# Flags pour les tests à exécuter
RUN_SYSTEM_INFO=true
RUN_INTER_VLAN=true
RUN_VPN=false
RUN_COMPARE_IFACES=true
RUN_BANDWIDTH=true
RUN_SCAN=false
RUN_FIREWALL=true
RUN_LATENCY_MONITOR=false
RUN_LOAD_SIM=false
RUN_DIAGNOSE=false

usage() {
    local exit_code="${1:-1}"
    cat << EOF
Usage: $0 [OPTIONS]

Script maître pour orchestrer tous les tests réseau

Options de configuration:
  -t TARGET         Cible pour tests inter-VLAN (défaut: 192.168.10.1)
  -V VPN_IF         Interface VPN pour tests VPN (ex: tun0, wg0)
  -s IPERF_SERVER   Serveur iperf3 pour tests de bande passante
  -n NETWORK        Réseau à scanner (ex: 192.168.1.0/24)
  -d DURATION       Durée des tests en secondes (défaut: 10)
  -o DIR            Répertoire de sortie (défaut: results)

Mode d'exécution:
  -m MODE           Mode: interactive (défaut), full, quick, custom
                    - interactive: Demande quels tests exécuter
                    - full: Tous les tests (sauf monitoring continu)
                    - quick: Tests rapides uniquement
                    - custom: Utiliser les flags --only-*

Sélection de tests (mode custom):
  --only-sysinfo    Seulement collecte d'infos système
  --only-vlan       Seulement tests inter-VLAN
  --only-vpn        Seulement tests VPN
  --only-ifaces     Seulement comparaison interfaces
  --only-bandwidth  Seulement tests de bande passante
  --only-scan       Seulement scan réseau
  --only-firewall   Seulement tests firewall
  --only-latency    Seulement monitoring latence
  --only-load       Seulement simulation de charge
  --only-diagnose   Seulement diagnostic de pertes

Autres options:
  -v, --verbose     Afficher les détails des tests en direct dans le terminal
  -h                Afficher cette aide

Exemples:
  $0                                              # Mode interactif
  $0 -v                                           # Mode interactif avec détails en direct
  $0 -m full -v -s 192.168.10.1 -t 192.168.10.1  # Tous les tests, verbose
  $0 -m quick                                     # Tests rapides
  $0 -m custom --only-bandwidth --only-vlan -s 192.168.10.1
EOF
    exit "$exit_code"
}

# Parse arguments
TEMP=$(getopt -o 't:V:s:n:d:o:m:vh' --long 'only-sysinfo,only-vlan,only-vpn,only-ifaces,only-bandwidth,only-scan,only-firewall,only-latency,only-load,only-diagnose,verbose,vpn-if:' -n 'run_all_tests.sh' -- "$@")
if [ $? -ne 0 ]; then
    usage
fi

eval set -- "$TEMP"
unset TEMP

CUSTOM_MODE=false
reset_test_selection() {
    RUN_SYSTEM_INFO=false
    RUN_INTER_VLAN=false
    RUN_VPN=false
    RUN_COMPARE_IFACES=false
    RUN_BANDWIDTH=false
    RUN_SCAN=false
    RUN_FIREWALL=false
    RUN_LATENCY_MONITOR=false
    RUN_LOAD_SIM=false
    RUN_DIAGNOSE=false
}

while true; do
    case "$1" in
        -t) VLAN_TARGET="$2"; shift 2 ;;
        -V|--vpn-if) VPN_INTERFACE="$2"; RUN_VPN=true; shift 2 ;;
        -s) IPERF_SERVER="$2"; shift 2 ;;
        -n) SCAN_NETWORK="$2"; RUN_SCAN=true; shift 2 ;;
        -d) DURATION="$2"; shift 2 ;;
        -o) RESULTS_DIR="$2"; shift 2 ;;
        -m) RUN_MODE="$2"; shift 2 ;;
        -v|--verbose) VERBOSE=true; shift ;;
        --only-sysinfo)
            CUSTOM_MODE=true
            reset_test_selection
            RUN_SYSTEM_INFO=true
            shift ;;
        --only-vlan)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_INTER_VLAN=true
            shift ;;
        --only-vpn)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_VPN=true
            shift ;;
        --only-ifaces)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_COMPARE_IFACES=true
            shift ;;
        --only-bandwidth)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_BANDWIDTH=true
            shift ;;
        --only-scan)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_SCAN=true
            shift ;;
        --only-firewall)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_FIREWALL=true
            shift ;;
        --only-latency)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_LATENCY_MONITOR=true
            shift ;;
        --only-load)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_LOAD_SIM=true
            shift ;;
        --only-diagnose)
            [ "$CUSTOM_MODE" = false ] && reset_test_selection
            CUSTOM_MODE=true; RUN_DIAGNOSE=true
            shift ;;
        -h) usage 0 ;;
        --) shift; break ;;
        *) echo "Erreur interne!"; exit 1 ;;
    esac
done

# Appliquer le mode
case "$RUN_MODE" in
    full)
        RUN_SYSTEM_INFO=true
        RUN_INTER_VLAN=true
        RUN_COMPARE_IFACES=true
        RUN_BANDWIDTH=true
        RUN_SCAN=true
        RUN_FIREWALL=true
        RUN_DIAGNOSE=true
        RUN_VPN=true
        # Monitoring et load sim sont exclus du mode full car ils sont longs/continus
        ;;
    quick)
        RUN_SYSTEM_INFO=true
        RUN_INTER_VLAN=true
        RUN_BANDWIDTH=true
        RUN_VPN=false
        RUN_COMPARE_IFACES=false
        RUN_SCAN=false
        RUN_FIREWALL=false
        RUN_LATENCY_MONITOR=false
        RUN_LOAD_SIM=false
        RUN_DIAGNOSE=false
        ;;
    custom)
        # Les flags --only-* ont déjà configuré les tests
        ;;
    interactive)
        # Mode interactif - on demandera plus tard
        ;;
    *)
        echo -e "${RED}Mode inconnu: $RUN_MODE${NC}"
        usage
        ;;
esac

# Créer le répertoire principal de résultats
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
MASTER_RESULTS_DIR="${RESULTS_DIR}/${TIMESTAMP}_master_suite"
mkdir -p "$MASTER_RESULTS_DIR"

SUMMARY_FILE="${MASTER_RESULTS_DIR}/master_summary.txt"
LOG_FILE="${MASTER_RESULTS_DIR}/master_log.txt"

# Fonction de logging
log_msg() {
    local msg="$1"
    echo -e "$msg" | tee -a "$LOG_FILE"
}

# Fonction pour exécuter un test
run_test() {
    local test_name="$1"
    local test_cmd="$2"
    local required="${3:-false}"
    local expected_duration="${4:-$DURATION}"

    echo ""
    log_msg "${CYAN}═══════════════════════════════════════════════════════${NC}"
    log_msg "${CYAN}► Exécution: $test_name${NC}"
    log_msg "${CYAN}═══════════════════════════════════════════════════════${NC}"
    echo ""

    local start_time=$(date +%s)
    local status=0

    if [ "$VERBOSE" = true ]; then
        echo -e "${YELLOW}Mode verbose: sortie détaillée affichée en direct (aussi sauvegardée dans $LOG_FILE)${NC}"
        echo ""
        if eval "$test_cmd" 2>&1 | tee -a "$LOG_FILE"; then
            status=0
        else
            status=${PIPESTATUS[0]}
        fi
    else
        echo -e "${YELLOW}Ce test peut prendre jusqu'à ~${expected_duration}s. Détails dans:${NC} $LOG_FILE"
        eval "$test_cmd" >> "$LOG_FILE" 2>&1 &
        local test_pid=$!

        # Barre de progression + minuteur/ETA partagés (lib_common.sh)
        _watch_pid "$test_pid" "$start_time" "$expected_duration" "$test_name"

        if wait "$test_pid"; then
            status=0
        else
            status=$?
        fi
    fi

    if [ "$status" -eq 0 ]; then
        local end_time=$(date +%s)
        local duration=$((end_time - start_time))
        log_msg "${GREEN}✓ $test_name terminé (${duration}s)${NC}"
        echo "$test_name,SUCCESS,$duration" >> "${MASTER_RESULTS_DIR}/test_results.csv"
        return 0
    else
        local end_time=$(date +%s)
        local duration=$((end_time - start_time))
        log_msg "${RED}✗ $test_name échoué${NC}"
        echo "$test_name,FAILED,$duration" >> "${MASTER_RESULTS_DIR}/test_results.csv"

        if [ "$required" = "true" ]; then
            log_msg "${RED}Test requis échoué - arrêt${NC}"
            exit 1
        fi
        return 1
    fi
}

# Mode interactif
if [ "$RUN_MODE" = "interactive" ]; then
    echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
    echo -e "${BLUE}    Suite de Tests Réseau - Mode Interactif${NC}"
    echo -e "${BLUE}═══════════════════════════════════════════════════════${NC}"
    echo ""
    echo "Sélectionnez les tests à exécuter:"
    echo ""

    read -p "Collecte d'infos système? (Y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Nn]$ ]] && RUN_SYSTEM_INFO=false

    read -p "Tests inter-VLAN? (Y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Nn]$ ]] && RUN_INTER_VLAN=false

    read -p "Tests VPN? (y/N) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] && RUN_VPN=true

    read -p "Comparaison interfaces? (Y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Nn]$ ]] && RUN_COMPARE_IFACES=false

    read -p "Tests de bande passante? (Y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Nn]$ ]] && RUN_BANDWIDTH=false

    read -p "Scan réseau? (y/N) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] && RUN_SCAN=true

    read -p "Tests firewall? (Y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Nn]$ ]] && RUN_FIREWALL=false

    read -p "Diagnostic de pertes? (y/N) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]] && RUN_DIAGNOSE=true

    echo ""
fi

# Affichage du plan
echo ""
log_msg "${BLUE}═══════════════════════════════════════════════════════${NC}"
log_msg "${BLUE}    Démarrage de la Suite de Tests Réseau${NC}"
log_msg "${BLUE}═══════════════════════════════════════════════════════${NC}"
echo ""
log_msg "${GREEN}Configuration:${NC}"
log_msg "  Répertoire de résultats: $MASTER_RESULTS_DIR"
log_msg "  Cible VLAN:              $VLAN_TARGET"
[ -n "$IPERF_SERVER" ] && log_msg "  Serveur iperf3:          $IPERF_SERVER"
[ -n "$VPN_INTERFACE" ] && log_msg "  Interface VPN:           $VPN_INTERFACE"
[ -n "$SCAN_NETWORK" ] && log_msg "  Réseau à scanner:        $SCAN_NETWORK"
log_msg "  Durée des tests:         ${DURATION}s"
echo ""
log_msg "${YELLOW}Tests planifiés:${NC}"
[ "$RUN_SYSTEM_INFO" = true ] && log_msg "  ✓ Collecte d'infos système"
[ "$RUN_INTER_VLAN" = true ] && log_msg "  ✓ Tests inter-VLAN"
[ "$RUN_VPN" = true ] && log_msg "  ✓ Tests VPN"
[ "$RUN_COMPARE_IFACES" = true ] && log_msg "  ✓ Comparaison interfaces"
[ "$RUN_BANDWIDTH" = true ] && log_msg "  ✓ Tests de bande passante"
[ "$RUN_SCAN" = true ] && log_msg "  ✓ Scan réseau"
[ "$RUN_FIREWALL" = true ] && log_msg "  ✓ Tests firewall"
[ "$RUN_LATENCY_MONITOR" = true ] && log_msg "  ✓ Monitoring latence"
[ "$RUN_LOAD_SIM" = true ] && log_msg "  ✓ Simulation de charge"
[ "$RUN_DIAGNOSE" = true ] && log_msg "  ✓ Diagnostic de pertes"
echo ""

# Initialiser le CSV de résultats
echo "test_name,status,duration_seconds" > "${MASTER_RESULTS_DIR}/test_results.csv"

# Exécution des tests
START_TIME=$(date +%s)

# En mode verbose, on propage -v aux sous-scripts pour voir le détail en direct
VFLAG=""
[ "$VERBOSE" = true ] && VFLAG="-v"

[ "$RUN_SYSTEM_INFO" = true ] && \
    run_test "Collecte d'infos système" \
    "$SCRIPT_DIR/gather_system_info.sh $VFLAG -o $MASTER_RESULTS_DIR" false 5

[ "$RUN_INTER_VLAN" = true ] && \
    run_test "Tests inter-VLAN" \
    "$SCRIPT_DIR/inter_vlan_test.sh $VFLAG -t $VLAN_TARGET -d $DURATION -o $MASTER_RESULTS_DIR" false "$((DURATION * 3 + 25))"

[ "$RUN_VPN" = true ] && [ -n "$VPN_INTERFACE" ] && \
    run_test "Tests VPN" \
    "$SCRIPT_DIR/vpn_test.sh $VFLAG -t $VLAN_TARGET -s $DURATION -d $MASTER_RESULTS_DIR" false "$((DURATION * 3 + 55))"

[ "$RUN_COMPARE_IFACES" = true ] && \
    run_test "Comparaison interfaces" \
    "$SCRIPT_DIR/compare_interfaces.sh $VFLAG -o $MASTER_RESULTS_DIR" false 10

[ "$RUN_BANDWIDTH" = true ] && [ -n "$IPERF_SERVER" ] && \
    run_test "Tests de bande passante" \
    "$SCRIPT_DIR/bandwidth_test.sh $VFLAG -t $IPERF_SERVER -d $DURATION -P 4 -o $MASTER_RESULTS_DIR" false "$((DURATION + 15))"

[ "$RUN_SCAN" = true ] && [ -n "$SCAN_NETWORK" ] && \
    run_test "Scan réseau" \
    "$SCRIPT_DIR/scan_lan.sh $VFLAG -n $SCAN_NETWORK -o $MASTER_RESULTS_DIR" false 60

[ "$RUN_FIREWALL" = true ] && \
    run_test "Tests firewall" \
    "$SCRIPT_DIR/test_firewall.sh $VFLAG -t $VLAN_TARGET -o $MASTER_RESULTS_DIR" false 30

[ "$RUN_DIAGNOSE" = true ] && \
    run_test "Diagnostic de pertes" \
    "$SCRIPT_DIR/diagnose_loss.sh $VFLAG -t $VLAN_TARGET -d $DURATION -o $MASTER_RESULTS_DIR" false "$((DURATION * 2 + 30))"

[ "$RUN_LOAD_SIM" = true ] && \
    run_test "Simulation de charge" \
    "$SCRIPT_DIR/simulate_load.sh $VFLAG -t $VLAN_TARGET -T $DURATION -o $MASTER_RESULTS_DIR" false "$((DURATION + 10))"

END_TIME=$(date +%s)
TOTAL_DURATION=$((END_TIME - START_TIME))

# Générer le résumé
{
    echo "═══════════════════════════════════════════════════════"
    echo "Résumé de la Suite de Tests Réseau"
    echo "═══════════════════════════════════════════════════════"
    echo ""
    echo "Date de début:    $(date -d @$START_TIME '+%Y-%m-%d %H:%M:%S')"
    echo "Date de fin:      $(date -d @$END_TIME '+%Y-%m-%d %H:%M:%S')"
    echo "Durée totale:     ${TOTAL_DURATION}s ($((TOTAL_DURATION / 60))min $((TOTAL_DURATION % 60))s)"
    echo ""
    echo "Résultats des tests:"
    echo ""

    while IFS=, read -r test_name status duration; do
        if [ "$test_name" != "test_name" ]; then
            if [ "$status" = "SUCCESS" ]; then
                echo "  ✓ $test_name - ${duration}s"
            else
                echo "  ✗ $test_name - ${duration}s"
            fi
        fi
    done < "${MASTER_RESULTS_DIR}/test_results.csv"

    echo ""
    echo "Statistiques:"
    total_tests=$(tail -n +2 "${MASTER_RESULTS_DIR}/test_results.csv" | wc -l)
    success_tests=$(grep ",SUCCESS," "${MASTER_RESULTS_DIR}/test_results.csv" | wc -l)
    failed_tests=$(grep ",FAILED," "${MASTER_RESULTS_DIR}/test_results.csv" | wc -l)

    echo "  Total de tests:   $total_tests"
    echo "  Succès:           $success_tests"
    echo "  Échecs:           $failed_tests"
    echo "  Taux de réussite: $((success_tests * 100 / total_tests))%"

    echo ""
    echo "Tous les résultats sauvegardés dans:"
    echo "  $MASTER_RESULTS_DIR"
    echo ""
    echo "Fichiers générés:"
    ls -lh "$MASTER_RESULTS_DIR" | tail -n +2 | awk '{print "  " $9 " (" $5 ")"}'

} | tee "$SUMMARY_FILE"

echo ""
log_msg "${GREEN}═══════════════════════════════════════════════════════${NC}"
log_msg "${GREEN}✓ Suite de tests terminée${NC}"
log_msg "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""

# Monitoring latence en dernier (si demandé) car c'est continu
if [ "$RUN_LATENCY_MONITOR" = true ]; then
    echo ""
    log_msg "${YELLOW}Lancement du monitoring de latence (Ctrl+C pour arrêter)...${NC}"
    exec "$SCRIPT_DIR/latency_monitor.sh" -o "$MASTER_RESULTS_DIR"
fi
