#!/bin/sh
# Une alerte envoyée à root arrive au relais avec l'expéditeur choisi.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

demarrer debian
dans sh -c 'install -m 755 /faux/pvesh /usr/local/bin/pvesh
    install -d -m 755 /var/lib/faux
    echo "{}" > /var/lib/faux/options.json
    ln -s /var/lib/faux/options.json /root/options.json
    install -m 755 /faux/transfert /usr/local/bin/transfert
    echo "root: \"|/usr/local/bin/transfert\"" >> /etc/aliases
    newaliases' || echec "préparation impossible"
docker exec -d "$machine" python3 /faux/relais.py

r='pve_mail_relayhost=[127.0.0.1]:2525'
regarder_sans_changer -e "$r" -e pve_mail_from=alertes@exemple.fr
jouer_ou_echec -e "$r" -e pve_mail_from=alertes@exemple.fr
dans grep -q '<alertes@exemple.fr>' /tmp/recus || echec "le relais n'a pas reçu l'expéditeur attendu : $(dans cat /tmp/recus)"
rejouer_sans_changement -e "$r" -e pve_mail_from=alertes@exemple.fr

if jouer -e "$r" -e pve_mail_from=refuse@exemple.fr; then
    echec "le relais refuse le message, et le rôle ne dit rien"
fi
grep -q 'refusé par le relais' "$journal" || echec "échec sans explication : $(grep -A3 fatal "$journal")"
