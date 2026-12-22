#!/bin/sh
# Fonctions communes aux sondes. À charger, pas à lancer.
cd "$(dirname "$0")/.." || exit 1
sonde=$(basename "$0" .sh)
machine=proxmox-homelab-$sonde
journal=$(mktemp)
trap 'docker rm -f "$machine" >/dev/null 2>&1; rm -f "$journal"' EXIT

echec() {
    echo "$1"
    exit 1
}

# Démarre une machine d'essai, sans privilège : le noyau de l'hôte est hors
# d'atteinte (/proc/sys y reste en lecture seule).
demarrer() {  # debian | alpine, puis les options de docker run en plus
    docker build -q -t "proxmox-homelab-$1" "sondes/images/$1" >/dev/null || echec "image $1 non construite"
    docker rm -f "$machine" >/dev/null 2>&1
    image=proxmox-homelab-$1
    shift
    if [ "$image" = proxmox-homelab-debian ]; then
        set -- "$@" --tmpfs /run --tmpfs /run/lock --cgroupns private --security-opt writable-cgroups=true
    else
        set -- "$@" --init
    fi
    docker run -d -t --name "$machine" --hostname pve.exemple.fr --tmpfs /tmp "$@" \
        -v "$PWD/sondes/faux:/faux:ro" "$image" >/dev/null || echec "machine non démarrée"
    [ "$image" = proxmox-homelab-alpine ] || attendre_systemd
}

attendre_systemd() {
    for _ in $(seq 1 30); do
        [ "$(dans systemctl is-system-running 2>/dev/null)" = running ] && return
        sleep 1
    done
    echec "systemd n'a pas fini de démarrer : $(dans systemctl --failed --no-legend 2>&1)"
}

dans() { docker exec "$machine" "$@"; }

# Joue le rôle de la sonde. Les arguments en plus vont à ansible-playbook.
connexion=community.docker.docker
jouer() {
    ANSIBLE_ROLES_PATH=roles ANSIBLE_PIPELINING=true ANSIBLE_HOST_KEY_CHECKING=false ansible-playbook -i "$machine," -c "$connexion" \
        sondes/jouer.yml -e "role=$sonde" "$@" >"$journal" 2>&1
}

jouer_ou_echec() { jouer "$@" || echec "le rôle échoue : $(grep -E -A3 'fatal|ERROR' "$journal" | head -8)"; }

# --check annonce les changements, sans échouer ni rien changer.
regarder_sans_changer() {
    avant=$(dans find /etc /opt /var/lib/faux -newer /proc/1/cmdline -type f 2>/dev/null | sort)
    jouer --check "$@" || echec "--check échoue : $(grep -E -A3 'fatal|ERROR' "$journal" | head -8)"
    [ "$(dans find /etc /opt /var/lib/faux -newer /proc/1/cmdline -type f 2>/dev/null | sort)" = "$avant" ] || echec "--check a modifié la machine"
}

rejouer_sans_changement() {
    jouer_ou_echec "$@"
    grep -q 'changed=0 ' "$journal" ||
        echec "rejouer change encore : $(grep -B9 '^changed' "$journal" | grep TASK | tr '\n' ' ')"
}
