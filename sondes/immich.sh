#!/bin/sh
# L'installation d'Immich, jusqu'aux services systemd. Podman ne peut pas tourner
# dans une machine d'essai : pour un vrai Immich, voir sondes/reel/immich.sh.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

mdp=MotDePasseEssai42
essai=$(mktemp -d)
trap 'docker rm -f "$machine" >/dev/null 2>&1; rm -rf "$essai" "$journal"' EXIT

refuse() {  # <message attendu> <situation> [réglages en plus]
    message=$1
    cas=$2
    shift 2
    jouer "$@" && echec "$cas : le rôle ne dit rien"
    grep -q "$message" "$journal" || echec "$cas : échec sans explication : $(grep -A3 -E 'fatal|ERROR' "$journal" | head -8)"
    ! grep -q "$mdp" "$journal" || echec "$cas : le mot de passe apparaît dans la sortie"
}
actifs() { dans systemctl list-units --plain --no-legend --state=active 'immich-*.service' | grep -v network | cut -d. -f1 | sort | tr '\n' ' '; }
lance() { dans sh -c "grep -h '^run .*--name[ =]$1 ' /var/lib/faux/podman.log | tail -1"; }

demarrer debian
dans mkdir -p /var/lib/faux
dans sh -c 'echo "NVRM version: NVIDIA UNIX x86_64 Kernel Module  580.119.02  Mon Dec  8" > /var/lib/faux/nvidia
    printf "#!/bin/sh\necho 580.119.02\n" > /usr/local/bin/nvidia-smi; chmod +x /usr/local/bin/nvidia-smi'

# Tout ce qui est facultatif, avec une fausse carte.
cat >"$essai/facultatif.yml" <<FIN
immich_db_password: $mdp
immich_address: 127.0.0.1
immich_nvidia_enabled: true
_immich_nvidia_version_file: /var/lib/faux/nvidia
immich_nginx_server_name: photos.exemple.fr
immich_db_hostname: base.exemple.fr
FIN

refuse 'immich_db_password est vide' "mot de passe oublié"
refuse 'immich_db_password est vide' "mot de passe avec un signe" -e "immich_db_password=\"$mdp\$x\""
dans test ! -e /opt/immich || echec "le rôle a commencé malgré le refus"

# Le vrai paquet, dont seul le programme est remplacé.
jouer_ou_echec -e immich_db_password=$mdp --tags podman
regarder_sans_changer -e "@$essai/facultatif.yml"
regarder_sans_changer -e immich_db_password=$mdp
dans cp /faux/podman /usr/bin/podman
refuse 'Immich ne répond pas' "Immich en panne" --diff -e immich_db_password=$mdp -e immich_start_timeout=5

docker exec -d "$machine" python3 /faux/immich.py
jouer_ou_echec -e immich_db_password=$mdp
[ "$(actifs)" = "immich-database immich-machine-learning immich-redis immich-server " ] || echec "il manque un service : $(actifs)"
[ "$(dans stat -c '%a %U' /opt/immich/immich-server.env /opt/immich/immich-database.env | sort -u)" = "600 root" ] || echec "un mot de passe est lisible par d'autres"
! dans sh -c 'cat /etc/containers/systemd/immich* /var/lib/faux/podman.log' | grep -q "$mdp" || echec "le mot de passe est dans la commande du conteneur"
lance immich-server | grep -q -- '/mnt/immich:/data ' || echec "les photos ne sont pas sur leur disque : $(lance immich-server)"
[ "$(dans systemctl show immich-server -p Restart --value)" = always ] || echec "Immich ne se relance pas"
dans sh -c 'ls /run/systemd/generator/multi-user.target.wants' | grep -q immich-server || echec "Immich ne démarre pas avec la machine"
dans systemctl show immich-server -p Environment | grep -q XDG_RUNTIME_DIR=/run/immich-server || echec "le réseau d'Immich dépend de la session de root"
! dans sh -c 'cat /etc/containers/systemd/immich* /etc/containers/containers.conf.d/* 2>/dev/null' | grep -qiE 'nvidia|cuda|proxy' || echec "la carte graphique ou le proxy sont réglés sans demande"
! dans dpkg -s nginx >/dev/null 2>&1 || echec "nginx est installé sans demande"
rejouer_sans_changement -e immich_db_password=$mdp

# Un réglage changé arrive jusqu'au conteneur.
jouer_ou_echec -e immich_db_password=$mdp -e immich_data_path=/srv/photos
lance immich-server | grep -q -- '/srv/photos:/data ' || echec "le nouveau réglage n'est pas appliqué"

refuse 'Aucun pilote NVIDIA' "carte absente" -e immich_db_password=$mdp -e immich_nvidia_enabled=true \
    -e _immich_nvidia_version_file=/absent

# Tout ce qui est facultatif, d'un coup.
dans cp /faux/nvidia-ctk /usr/local/bin/
jouer_ou_echec -e "@$essai/facultatif.yml"
dans grep -q 'kind: nvidia.com/gpu' /etc/cdi/nvidia.yaml || echec "Podman ne connaît pas la carte"
for nom in immich-server immich-machine-learning; do
    lance $nom | grep -qE -- '--device[ =]nvidia.com/gpu=all' || echec "$nom ne reçoit pas la carte : $(lance $nom)"
done
lance immich-machine-learning | grep -q -- '-cuda$' || echec "la reconnaissance d'images ignore la carte"
dans curl -s -m 10 -H 'Host: photos.exemple.fr' http://127.0.0.1/api/server/ping | grep -q pong || echec "Immich ne répond pas derrière nginx"
[ "$(actifs)" = "immich-machine-learning immich-redis immich-server " ] || echec "la base intégrée tourne encore : $(actifs)"
dans grep -q '^DB_HOSTNAME=base.exemple.fr' /opt/immich/immich-server.env || echec "Immich ignore la base à part"
rejouer_sans_changement -e "@$essai/facultatif.yml"

# Le proxy en dernier, sans téléchargement : celui de l'essai n'existe pas.
cat >"$essai/proxy.yml" <<FIN
immich_db_password: $mdp
immich_proxy:
  http_proxy: http://proxy.exemple.fr:3128
  https_proxy: http://proxy.exemple.fr:3128
FIN
jouer_ou_echec -e "@$essai/proxy.yml"
dans grep -q 'https_proxy=http://proxy.exemple.fr:3128' /etc/containers/containers.conf.d/immich-proxy.conf || echec "Podman ignore le proxy"
dans grep -q 'no_proxy=.*,immich-database,immich-machine-learning,immich-server' /etc/containers/containers.conf.d/immich-proxy.conf || echec "les conteneurs se parlent à travers le proxy"
lance immich-machine-learning | grep -q HF_HUB_DISABLE_XET=1 || echec "les modèles se bloqueront derrière le proxy"
