#!/bin/sh
# Un conteneur neuf reçoit sa base, sans perdre son accès.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

demarrer debian
ca=$(mktemp -d)
trap 'docker rm -f "$machine" >/dev/null 2>&1; rm -rf "$journal" "$ca"' EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=Autorite d essai" \
    -keyout "$ca/ca.key" -out "$ca/ca.crt" 2>/dev/null

cat > "$ca/reglages.yml" <<FIN
lxc_base_proxy:
  http_proxy: http://proxy.exemple.fr:3128
  https_proxy: http://proxy.exemple.fr:3128
  no_proxy: localhost
lxc_base_ca_certificates: ["$ca/ca.crt"]
lxc_base_node_exporter_enabled: true
FIN

# Les paquets d'abord, sans proxy : celui de l'essai n'existe pas.
jouer_ou_echec -e lxc_base_node_exporter_enabled=true
jouer_ou_echec -e "@$ca/reglages.yml"

dans locale -a | grep -qi 'fr_FR.utf8' || echec "la langue n'est pas générée"
dans grep -q '^LANG=fr_FR.UTF-8' /etc/default/locale || echec "la langue n'est pas réglée"
dans dpkg -s acl ca-certificates >/dev/null 2>&1 || echec "il manque des paquets"
dans sh -lc env | grep -q proxy.exemple.fr || echec "le proxy n'est pas dans l'environnement"
dans apt-config dump Acquire::http::Proxy | grep -q proxy.exemple.fr || echec "APT ignore le proxy"
docker cp -q "$ca/ca.crt" "$machine:/root/ca.crt"
dans openssl verify /root/ca.crt >/dev/null 2>&1 || echec "l'autorité de certification n'est pas reconnue"
dans curl -s -m 10 http://127.0.0.1:9100/metrics | grep -q '^node_uname_info' || echec "node_exporter ne répond pas"
[ "$(dans systemctl is-active ssh)" = active ] || echec "SSH a été coupé sans qu'on le demande"
rejouer_sans_changement -e "@$ca/reglages.yml"

# Par une vraie connexion SSH, sous ses deux noms.
ssh-keygen -q -t ed25519 -N '' -f "$ca/cle"
docker cp -q "$ca/cle.pub" "$machine:/root/cle.pub"
dans sh -c 'install -d -m 700 /root/.ssh && install -m 600 /root/cle.pub /root/.ssh/authorized_keys'
adresse=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$machine")
for connexion in ssh ansible.builtin.ssh; do
    jouer -u root --private-key "$ca/cle" -e "ansible_host=$adresse" -e lxc_base_ssh_stopped=true &&
        echec "le rôle accepte de couper SSH en passant par $connexion"
    grep -q 'lxc_base_ssh_stopped couperait SSH' "$journal" ||
        echec "échec par $connexion, mais pas pour la bonne raison : $(grep -A3 -E 'fatal|ERROR' "$journal" | head -5)"
done
connexion=community.docker.docker
[ "$(dans systemctl is-active ssh)" = active ] || echec "SSH a été coupé malgré le refus"
jouer_ou_echec -e "@$ca/reglages.yml" -e lxc_base_ssh_stopped=true
[ "$(dans systemctl is-active ssh)" = inactive ] || echec "SSH tourne encore alors qu'on demande son arrêt"
