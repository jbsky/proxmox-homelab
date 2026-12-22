#!/bin/sh
# La gate : joue TOUTES les sondes, chacune sur sa machine d'essai.
# Usage : sh gate.sh
cd "$(dirname "$0")" || exit 1
for outil in docker ansible-playbook openssl; do
    command -v "$outil" >/dev/null || { echo "Il manque l'outil $outil."; exit 2; }
done

bilan=$(mktemp -d)
trap 'rm -rf "$bilan"' EXIT
sondes=""
for fichier in sondes/*.sh; do
    nom=$(basename "$fichier" .sh)
    [ "$nom" = outils ] || sondes="$sondes $nom"
done

for nom in $sondes; do
    { sh "sondes/$nom.sh" >"$bilan/$nom.log" 2>&1 && touch "$bilan/$nom.ok"; } &
done
wait

total=0
rouges=0
for nom in $sondes; do
    total=$((total + 1))
    if [ -e "$bilan/$nom.ok" ]; then
        echo "OK     $nom"
    else
        echo "ECHEC  $nom : $(cat "$bilan/$nom.log")"
        rouges=$((rouges + 1))
    fi
done

if [ "$total" -eq 0 ] || [ "$rouges" -gt 0 ]; then
    echo "GATE ROUGE : $rouges sonde(s) sur $total en échec"
    exit 1
fi
echo "GATE VERTE : $total sondes sur $total"
