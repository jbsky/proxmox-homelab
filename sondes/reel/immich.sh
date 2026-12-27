#!/bin/sh
# Un vrai Immich, sur une vraie machine JETABLE : un conteneur LXC Debian neuf, avec
# l'option nesting, 6 Go de mémoire et 20 Go de disque. La gate ne lance pas cet essai.
# Usage : sh sondes/reel/immich.sh <adresse> [réglages en plus]
# shellcheck source=../outils.sh
. "$(dirname "$0")/../outils.sh"
cd .. || exit 1
trap 'rm -f "$journal"' EXIT
machine=${1:?donnez une machine jetable}
shift
sonde=immich
connexion=ssh
mdp=MotDePasseEssai42

dans() { ssh -o BatchMode=yes "root@$machine" "$@"; }
installer() { "$commande" -u root -e "immich_db_password=$mdp" "$@"; }
api() {  # <chemin> [options de curl]
    chemin=$1
    shift
    curl --noproxy '*' -s -m 30 -H "Authorization: Bearer $jeton" "$@" "http://$machine:2283/api/$chemin"
}
champ() { python3 -c 'import json,sys; print(json.load(sys.stdin)[sys.argv[1]])' "$1"; }
attendre() {  # <secondes> <ce qui manque> <commande…>
    fin=$(($(date +%s) + $1))
    manque=$2
    shift 2
    until "$@"; do
        [ "$(date +%s)" -lt "$fin" ] || echec "$manque"
        sleep 5
    done
}
repond() { api server/ping | grep -q pong; }
vignette() { [ "$(api "assets/$photo/thumbnail" -o /dev/null -w '%{http_code}')" = 200 ]; }
analysee() { [ "$(dans podman exec immich-database psql -U postgres -d immich -tAc "'select count(*) from smart_search'")" = 1 ]; }
trouvee() { api search/smart -H 'Content-Type: application/json' -d '{"query":"a red square"}' | grep -q "$photo"; }

! dans test -e /opt/immich || echec "un Immich est déjà là : cet essai demande une machine neuve"

commande=jouer_ou_echec
installer "$@"
commande=rejouer_sans_changement
installer "$@"
[ -z "$(dans systemctl --failed --no-legend)" ] || echec "un service est en échec : $(dans systemctl --failed --no-legend)"

# Une photo arrive, sa vignette est faite, et on la retrouve en la décrivant.
api auth/admin-sign-up -H 'Content-Type: application/json' -d "{\"email\":\"essai@exemple.fr\",\"password\":\"$mdp\",\"name\":\"Essai\"}" >/dev/null
jeton=$(api auth/login -H 'Content-Type: application/json' -d "{\"email\":\"essai@exemple.fr\",\"password\":\"$mdp\"}" | champ accessToken) || echec "connexion impossible"
image=$(mktemp)
python3 - "$image" <<'FIN'
import struct, sys, zlib
bloc = lambda nom, corps: struct.pack(">I", len(corps)) + nom + corps + struct.pack(">I", zlib.crc32(nom + corps))
lignes = (b"\0" + b"\xe0\x10\x10" * 400) * 400
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", 400, 400, 8, 2, 0, 0, 0))
                              + bloc(b"IDAT", zlib.compress(lignes)) + bloc(b"IEND", b""))
FIN
date=2026-01-01T12:00:00.000Z
photo=$(api assets -F "assetData=@$image;filename=carre.png;type=image/png" -F "fileCreatedAt=$date" -F "fileModifiedAt=$date" | champ id) || echec "la photo n'est pas acceptée"
rm -f "$image"
attendre 120 "la vignette n'est pas faite" vignette
# Une recherche faite pendant le téléchargement des modèles échoue, puis échoue encore
# jusqu'au redémarrage du service : on attend d'abord la fin de l'analyse.
attendre 900 "la photo n'est pas analysée" analysee
attendre 120 "la photo n'est pas reconnue" trouvee
[ -n "$(dans find /mnt/immich/upload -name '*.png')" ] || echec "la photo n'est pas sur son disque"

# La machine redémarre : tout revient seul, photo comprise.
dans systemctl reboot
sleep 10
attendre 300 "Immich ne revient pas après un redémarrage" repond
vignette || echec "la photo a disparu après un redémarrage"

# Une base à part, qui démarre après Immich.
dans podman run -d --name base-a-part --network immich -e POSTGRES_USER=photos -e POSTGRES_DB=photos \
    -e "POSTGRES_PASSWORD=$mdp" ghcr.io/immich-app/postgres:19-vectorchord1.5.0 >/dev/null || echec "base à part non démarrée"
a_part() { installer -e immich_db_hostname=base-a-part -e immich_db_username=photos -e immich_db_name=photos "$@"; }
commande=jouer_ou_echec
a_part "$@"
! dans systemctl is-active --quiet immich-database || echec "la base intégrée tourne encore"
[ "$(dans podman exec base-a-part psql -U photos -d photos -tAc "'select count(*) from \"user\"'")" = 0 ] || echec "Immich n'utilise pas la base à part"
dans podman stop base-a-part >/dev/null
dans systemctl restart immich-server
sleep 60
dans podman start base-a-part >/dev/null
attendre 180 "Immich n'a pas attendu sa base" repond

# Le mauvais mot de passe : la preuve que répondre veut bien dire « base comprise ».
mdp=MauvaisMotDePasse
commande=jouer
a_part "$@" -e immich_start_timeout=60 && echec "un mauvais mot de passe de base passe inaperçu"
grep -q 'password authentication failed' "$journal" || echec "le journal montré ne dit pas pourquoi"
! grep -q "$mdp" "$journal" || echec "le mot de passe apparaît dans la sortie"
echo "Immich est vérifié sur $machine. Vous pouvez détruire cette machine."
