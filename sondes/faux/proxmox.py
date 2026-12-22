#!/usr/bin/env python3
"""Faux Proxmox : l'API réduite à ce que l'exporteur demande."""
import http.server
import json
import ssl
import urllib.parse

REPONSES = {
    "/version": {"version": "9.0", "release": "9.0", "repoid": "essai"},
    "/cluster/status": [
        {"type": "node", "id": "node/pve", "name": "pve", "online": 1, "local": 1,
         "nodeid": 0, "ip": "192.0.2.1", "level": ""}],
    "/nodes/pve/subscription": {"status": "notfound"},
    "/cluster/config/qdevice": {},
    "/nodes": [{"node": "pve", "status": "online", "id": "node/pve", "type": "node"}],
    "/cluster/resources": [
        {"type": "node", "id": "node/pve", "node": "pve", "status": "online",
         "cpu": 0.1, "maxcpu": 4, "mem": 1, "maxmem": 2, "disk": 1, "maxdisk": 2, "uptime": 60}],
}


class Api(http.server.BaseHTTPRequestHandler):
    def repondre(self, code, donnees):
        corps = json.dumps({"data": donnees}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(corps)))
        self.end_headers()
        self.wfile.write(corps)

    def do_POST(self):
        taille = int(self.headers.get("Content-Length", 0))
        recu = urllib.parse.parse_qs(self.rfile.read(taille).decode())
        if recu.get("password") == ["bon-mot-de-passe"]:
            self.repondre(200, {"ticket": "essai", "CSRFPreventionToken": "essai",
                                "username": recu["username"][0]})
        else:
            self.repondre(401, None)

    def do_GET(self):
        chemin = urllib.parse.urlparse(self.path).path.removeprefix("/api2/json")
        self.repondre(200, REPONSES.get(chemin, []))


serveur = http.server.ThreadingHTTPServer(("127.0.0.1", 8006), Api)
contexte = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
contexte.load_cert_chain("/root/faux.pem")
serveur.socket = contexte.wrap_socket(serveur.socket, server_side=True)
serveur.serve_forever()
