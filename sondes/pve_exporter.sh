#!/bin/sh
# Les mesures de Proxmox sont servies, et restent servies après une mise à jour.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

mesures() { dans curl -s -m 15 "http://127.0.0.1:9333/pve?target=127.0.0.1"; }
verifier() { mesures | grep '^pve_up{id="node/pve"} 1' >/dev/null || echec "$1 : $(mesures | head -3)"; }

demarrer alpine
dans openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=127.0.0.1 \
    -keyout /root/faux.key -out /root/faux.crt 2>/dev/null
dans sh -c 'cat /root/faux.key /root/faux.crt > /root/faux.pem'
docker exec -d "$machine" python3 /faux/proxmox.py

regler() {
    "$@" -e pve_exporter_port=9333 -e "pve_exporter_pve_verify_ssl=$certificat" \
        -e "pve_exporter_check_target=$cible" -e "pve_exporter_pve_password=$mdp"
}
doit_echouer() {  # <message attendu> <ce qui passe inaperçu>
    regler jouer --tags config,service,check && echec "$2 passe inaperçu"
    grep -q "$1" "$journal" || echec "$2 : échec sans explication"
    ! grep -q "$mdp" "$journal" || echec "le mot de passe apparaît dans la sortie"
}

mdp=bon-mot-de-passe
certificat=false
cible=""
doit_echouer 'Il manque un réglage' "l'oubli de l'adresse de Proxmox"

cible=127.0.0.1
regler jouer_ou_echec
verifier "les mesures ne sont pas servies"
[ "$(dans stat -c %a /opt/pve-exporter/pve.yml)" = 600 ] || echec "le mot de passe est lisible par d'autres"
regler rejouer_sans_changement

# Un changement de version de Python laisse le venv sans ses paquets.
dans sh -c 'rm -rf /opt/pve-exporter/venv/lib/python3*; rc-service pve-exporter stop >/dev/null'
regler jouer_ou_echec
verifier "le service ne s'est pas réparé"

certificat=true
doit_echouer 'Aucune mesure' "un certificat auto-signé"
certificat=false
mdp=faux-mot-de-passe
doit_echouer 'Aucune mesure' "un mauvais mot de passe"
