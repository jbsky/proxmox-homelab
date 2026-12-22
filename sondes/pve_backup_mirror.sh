#!/bin/sh
# Les sauvegardes arrivent sur la seconde machine, et rien n'est effacé à tort.
# La machine d'essai joue les deux rôles : elle se copie à elle-même par SSH.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

source=/mnt/pve/backup
copie=/mnt/nas
demarrer debian --tmpfs $source --tmpfs $copie
dans sh -c "chmod 755 $copie && mkdir -p $source/dump $source/images /root/.ssh /srv/vide/dump
    head -c 300000 /dev/urandom > $source/dump/vzdump-qemu-100.vma.zst
    head -c 1000 /dev/urandom > $source/dump/ancienne.vma.zst
    echo partiel > $source/dump/vzdump-qemu-101.dat
    echo image > '$source/images/un nom avec espaces.raw'" || echec "préparation impossible"

miroir() {  # <commande : jouer, rejouer…> [réglages en plus]
    commande=$1
    shift
    "$commande" -e pve_backup_mirror_host=127.0.0.1 -e "pve_backup_mirror_dest=$copie" \
        -e '{"pve_backup_mirror_dirs": ["dump", "images"]}' "$@"
}
refuse() {  # <message attendu> <situation> [réglages en plus] : le rôle échoue et le dit
    message=$1
    cas=$2
    shift 2
    miroir jouer "$@" && echec "$cas : le rôle ne dit rien"
    grep -q "$message" "$journal" || echec "$cas : échec sans explication : $(grep -A3 fatal "$journal" | head -5)"
}
script() { dans pve-backup-mirror >"$journal" 2>&1; }
script_refuse() {  # <message attendu> <situation>
    script && echec "$2 : le script ne dit rien"
    grep -q "$1" "$journal" || echec "$2 : échec sans explication : $(head -3 "$journal")"
}
contenu() { dans sh -c "cd $copie && find . -type f -exec sha256sum {} + | sort"; }

# Tant que la seconde machine n'est pas prête, rien n'est planifié ni écrit.
refuse 'ssh-ed25519 ' "clé non autorisée"
dans sh -c 'ssh-keygen -y -f /root/.ssh/pve_backup_mirror > /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys'
refuse 'sans le fichier .miroir-proxmox' "mauvais disque branché"
script_refuse "Rien n'est copié" "mauvais disque branché"
[ -z "$(contenu)" ] || echec "le script a écrit sur le mauvais disque"
dans test ! -e /etc/cron.d/pve-backup-mirror || echec "la copie est planifiée alors que rien n'est prêt"

# La copie, telle que cron la lance.
dans touch $copie/.miroir-proxmox
miroir jouer_ou_echec
dans sh -c "grep -v '^#' /etc/cron.d/pve-backup-mirror | grep -q '^30 6 \* \* \* root /usr/local/sbin/pve-backup-mirror\$'" ||
    echec "la copie n'est pas planifiée : $(dans cat /etc/cron.d/pve-backup-mirror)"
script || echec "la copie échoue : $(cat "$journal")"
[ ! -s "$journal" ] || echec "la copie réussit mais écrit quelque chose, cron enverrait une alerte : $(cat "$journal")"
dans test ! -e $copie/dump/vzdump-qemu-101.dat || echec "un fichier exclu a été copié"

# L'aller-retour : ce qui revient de la copie est ce qui était parti.
dans scp -q -i /root/.ssh/pve_backup_mirror 127.0.0.1:$copie/dump/vzdump-qemu-100.vma.zst /tmp/restauree
dans cmp /tmp/restauree $source/dump/vzdump-qemu-100.vma.zst || echec "la sauvegarde restaurée est différente"
dans cmp "$copie/images/un nom avec espaces.raw" "$source/images/un nom avec espaces.raw" || echec "le deuxième dossier n'est pas copié"

dans rm $source/dump/ancienne.vma.zst
script || echec "la deuxième copie échoue : $(cat "$journal")"
dans test ! -e $copie/dump/ancienne.vma.zst || echec "une sauvegarde retirée reste sur la copie"
miroir rejouer_sans_changement

# rsync absent d'en face, ou disque en lecture seule : le rôle le voit tout de suite.
dans mv /usr/bin/rsync /usr/bin/rsync.absent
refuse 'rsync manque' "rsync absent d'en face"
dans mv /usr/bin/rsync.absent /usr/bin/rsync
dans useradd -m invite
dans sh -c 'cp -r /root/.ssh /home/invite/ && chown -R invite /home/invite/.ssh'
refuse 'écriture interdite' "compte sans droit d'écrire" -e pve_backup_mirror_user=invite

# La destination peut être un dossier du disque, comme un partage de NAS.
dans sh -c "mkdir $copie/partage && touch $copie/partage/.miroir-proxmox"
miroir jouer_ou_echec -e "pve_backup_mirror_dest=$copie/partage" -e "pve_backup_mirror_mount=$copie"
script || echec "la copie dans un partage échoue : $(cat "$journal")"
dans test -e $copie/partage/dump/vzdump-qemu-100.vma.zst || echec "rien n'est arrivé dans le partage"
dans rm -r $copie/partage
miroir jouer_ou_echec

# À partir d'ici, plus rien ne doit bouger sur la copie.
avant=$(contenu)
inchangee() { [ "$(contenu)" = "$avant" ] || echec "$1 : la copie a été modifiée"; }

dans mv $source/dump $source/ailleurs
dans mkdir $source/dump
script_refuse "dump est absent ou vide" "dossier vidé"
inchangee "dossier vidé"
dans sh -c "rmdir $source/dump && mv $source/ailleurs $source/dump"

docker exec -d "$machine" flock /run/pve-backup-mirror.lock sleep 60
for _ in 1 2 3 4 5; do dans flock -n /run/pve-backup-mirror.lock true || break; sleep 1; done
script_refuse "n'est pas fini" "deux passages en même temps"
dans pkill -f 'sleep 60'

refuse "n'est pas monté" "disque de départ non monté" -e pve_backup_mirror_source=/srv/vide
script_refuse "n'est pas monté" "disque de départ non monté"
inchangee "disque de départ non monté"

dans touch /srv/vide/.miroir-proxmox
refuse "non monté" "disque d'arrivée non monté" -e pve_backup_mirror_dest=/srv/vide
script_refuse "non monté" "disque d'arrivée non monté"
[ -z "$(dans ls -A /srv/vide/dump)" ] || echec "le script a écrit à côté du disque d'arrivée"
