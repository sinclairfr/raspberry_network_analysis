#!/usr/bin/env python3
"""
network_exporter.py - Exporter Prometheus personnalisé pour métriques réseau avancées
Expose des métriques réseau détaillées sur le port 9101
"""

import time
import subprocess
import re
import socket
from http.server import HTTPServer, BaseHTTPRequestHandler
from typing import Dict, List, Tuple
import psutil

# Configuration
PORT = 9101
TARGETS = [
    "8.8.8.8",      # Google DNS
    "1.1.1.1",      # Cloudflare DNS
    "192.168.1.1"   # Gateway (à adapter)
]

class NetworkMetrics:
    """Collecteur de métriques réseau"""

    def __init__(self):
        self.hostname = socket.gethostname()

    def get_interface_stats(self) -> Dict[str, Dict[str, int]]:
        """Récupère les statistiques des interfaces réseau"""
        stats = psutil.net_io_counters(pernic=True)
        return {
            iface: {
                'bytes_sent': stat.bytes_sent,
                'bytes_recv': stat.bytes_recv,
                'packets_sent': stat.packets_sent,
                'packets_recv': stat.packets_recv,
                'errin': stat.errin,
                'errout': stat.errout,
                'dropin': stat.dropin,
                'dropout': stat.dropout,
            }
            for iface, stat in stats.items()
            if not iface.startswith(('lo', 'docker', 'veth', 'br-'))
        }

    def get_interface_speed(self, interface: str) -> int:
        """Récupère la vitesse de l'interface en Mbps"""
        try:
            result = subprocess.run(
                ['ethtool', interface],
                capture_output=True,
                text=True,
                timeout=2
            )
            for line in result.stdout.split('\n'):
                if 'Speed:' in line:
                    match = re.search(r'(\d+)Mb/s', line)
                    if match:
                        return int(match.group(1))
        except (subprocess.TimeoutExpired, FileNotFoundError, PermissionError):
            pass
        return 0

    def get_connection_count(self) -> Dict[str, int]:
        """Compte les connexions par état"""
        connections = psutil.net_connections()
        counts = {
            'ESTABLISHED': 0,
            'TIME_WAIT': 0,
            'CLOSE_WAIT': 0,
            'LISTEN': 0,
            'SYN_SENT': 0,
            'SYN_RECV': 0,
        }

        for conn in connections:
            status = conn.status
            if status in counts:
                counts[status] += 1

        return counts

    def ping_target(self, target: str) -> Tuple[bool, float, float]:
        """
        Ping une cible et retourne (success, min_rtt, avg_rtt)
        """
        try:
            result = subprocess.run(
                ['ping', '-c', '3', '-W', '2', target],
                capture_output=True,
                text=True,
                timeout=10
            )

            if result.returncode == 0:
                # Extraire les statistiques
                for line in result.stdout.split('\n'):
                    if 'rtt min/avg/max/mdev' in line or 'round-trip' in line:
                        # Format: rtt min/avg/max/mdev = 1.234/2.345/3.456/0.567 ms
                        match = re.search(r'= ([\d.]+)/([\d.]+)/([\d.]+)/([\d.]+)', line)
                        if match:
                            min_rtt = float(match.group(1))
                            avg_rtt = float(match.group(2))
                            return True, min_rtt, avg_rtt
                return True, 0.0, 0.0
            else:
                return False, 0.0, 0.0
        except (subprocess.TimeoutExpired, FileNotFoundError):
            return False, 0.0, 0.0

    def get_dns_resolution_time(self, hostname: str = 'google.com') -> float:
        """Mesure le temps de résolution DNS en ms"""
        try:
            start = time.time()
            socket.gethostbyname(hostname)
            duration = (time.time() - start) * 1000
            return duration
        except socket.gaierror:
            return -1.0

    def format_prometheus_metrics(self) -> str:
        """Formate toutes les métriques au format Prometheus"""
        lines = []

        # Métrique d'information
        lines.append('# HELP network_exporter_info Information about the network exporter')
        lines.append('# TYPE network_exporter_info gauge')
        lines.append(f'network_exporter_info{{hostname="{self.hostname}"}} 1')
        lines.append('')

        # Statistiques des interfaces
        lines.append('# HELP network_interface_bytes_sent_total Total bytes sent on interface')
        lines.append('# TYPE network_interface_bytes_sent_total counter')
        lines.append('# HELP network_interface_bytes_recv_total Total bytes received on interface')
        lines.append('# TYPE network_interface_bytes_recv_total counter')
        lines.append('# HELP network_interface_packets_sent_total Total packets sent on interface')
        lines.append('# TYPE network_interface_packets_sent_total counter')
        lines.append('# HELP network_interface_packets_recv_total Total packets received on interface')
        lines.append('# TYPE network_interface_packets_recv_total counter')
        lines.append('# HELP network_interface_errors_in_total Total input errors on interface')
        lines.append('# TYPE network_interface_errors_in_total counter')
        lines.append('# HELP network_interface_errors_out_total Total output errors on interface')
        lines.append('# TYPE network_interface_errors_out_total counter')
        lines.append('# HELP network_interface_drops_in_total Total input drops on interface')
        lines.append('# TYPE network_interface_drops_in_total counter')
        lines.append('# HELP network_interface_drops_out_total Total output drops on interface')
        lines.append('# TYPE network_interface_drops_out_total counter')
        lines.append('# HELP network_interface_speed_mbps Interface speed in Mbps')
        lines.append('# TYPE network_interface_speed_mbps gauge')

        iface_stats = self.get_interface_stats()
        for iface, stats in iface_stats.items():
            lines.append(f'network_interface_bytes_sent_total{{interface="{iface}"}} {stats["bytes_sent"]}')
            lines.append(f'network_interface_bytes_recv_total{{interface="{iface}"}} {stats["bytes_recv"]}')
            lines.append(f'network_interface_packets_sent_total{{interface="{iface}"}} {stats["packets_sent"]}')
            lines.append(f'network_interface_packets_recv_total{{interface="{iface}"}} {stats["packets_recv"]}')
            lines.append(f'network_interface_errors_in_total{{interface="{iface}"}} {stats["errin"]}')
            lines.append(f'network_interface_errors_out_total{{interface="{iface}"}} {stats["errout"]}')
            lines.append(f'network_interface_drops_in_total{{interface="{iface}"}} {stats["dropin"]}')
            lines.append(f'network_interface_drops_out_total{{interface="{iface}"}} {stats["dropout"]}')

            speed = self.get_interface_speed(iface)
            if speed > 0:
                lines.append(f'network_interface_speed_mbps{{interface="{iface}"}} {speed}')

        lines.append('')

        # Connexions
        lines.append('# HELP network_connections_total Number of network connections by state')
        lines.append('# TYPE network_connections_total gauge')

        conn_counts = self.get_connection_count()
        for state, count in conn_counts.items():
            lines.append(f'network_connections_total{{state="{state}"}} {count}')

        lines.append('')

        # Tests de ping
        lines.append('# HELP network_ping_success Ping success (1) or failure (0)')
        lines.append('# TYPE network_ping_success gauge')
        lines.append('# HELP network_ping_rtt_min_ms Minimum RTT in milliseconds')
        lines.append('# TYPE network_ping_rtt_min_ms gauge')
        lines.append('# HELP network_ping_rtt_avg_ms Average RTT in milliseconds')
        lines.append('# TYPE network_ping_rtt_avg_ms gauge')

        for target in TARGETS:
            success, min_rtt, avg_rtt = self.ping_target(target)
            lines.append(f'network_ping_success{{target="{target}"}} {1 if success else 0}')
            if success:
                lines.append(f'network_ping_rtt_min_ms{{target="{target}"}} {min_rtt}')
                lines.append(f'network_ping_rtt_avg_ms{{target="{target}"}} {avg_rtt}')

        lines.append('')

        # Résolution DNS
        lines.append('# HELP network_dns_resolution_ms DNS resolution time in milliseconds')
        lines.append('# TYPE network_dns_resolution_ms gauge')
        dns_time = self.get_dns_resolution_time()
        if dns_time >= 0:
            lines.append(f'network_dns_resolution_ms{{hostname="google.com"}} {dns_time:.2f}')

        lines.append('')

        return '\n'.join(lines)


class MetricsHandler(BaseHTTPRequestHandler):
    """Handler HTTP pour servir les métriques"""

    def do_GET(self):
        if self.path == '/metrics':
            try:
                collector = NetworkMetrics()
                metrics = collector.format_prometheus_metrics()

                self.send_response(200)
                self.send_header('Content-Type', 'text/plain; version=0.0.4')
                self.end_headers()
                self.wfile.write(metrics.encode('utf-8'))
            except Exception as e:
                self.send_response(500)
                self.end_headers()
                self.wfile.write(f"Error: {str(e)}".encode('utf-8'))
        elif self.path == '/':
            self.send_response(200)
            self.send_header('Content-Type', 'text/html')
            self.end_headers()
            html = f"""
            <html>
            <head><title>Network Exporter</title></head>
            <body>
                <h1>Network Exporter</h1>
                <p>Custom network metrics exporter for Prometheus</p>
                <p><a href="/metrics">Metrics</a></p>
            </body>
            </html>
            """
            self.wfile.write(html.encode('utf-8'))
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, format, *args):
        """Surcharge pour logger proprement"""
        print(f"{self.address_string()} - [{self.log_date_time_string()}] {format % args}")


def main():
    print(f"Network Exporter démarré sur le port {PORT}")
    print(f"Métriques disponibles sur http://0.0.0.0:{PORT}/metrics")
    print(f"Cibles de ping: {', '.join(TARGETS)}")
    print("Appuyez sur Ctrl+C pour arrêter")

    server = HTTPServer(('0.0.0.0', PORT), MetricsHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nArrêt du serveur...")
        server.shutdown()


if __name__ == '__main__':
    main()
