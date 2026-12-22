#!/bin/sh
# Aucune touche ne peut éteindre, redémarrer ou endormir le serveur.
# shellcheck source=outils.sh
. "$(dirname "$0")/outils.sh"

lire() {
    dans busctl get-property org.freedesktop.login1 /org/freedesktop/login1 \
        org.freedesktop.login1.Manager "$1"
}

demarrer debian
[ "$(lire HandlePowerKey)" = 's "poweroff"' ] || echec "la machine d'essai ne ressemble pas à un vrai serveur"

regarder_sans_changer -e pve_power_limit_sysrq=false

# Le noyau est celui de l'hôte : la partie SysRq n'est pas jouée ici.
jouer_ou_echec -e pve_power_limit_sysrq=false
for touche in HandlePowerKey HandlePowerKeyLongPress HandleSuspendKey HandleHibernateKey HandleRebootKey HandleLidSwitch; do
    [ "$(lire $touche)" = 's "ignore"' ] || echec "$touche agit encore : $(lire $touche)"
done
for cible in sleep suspend hibernate hybrid-sleep ctrl-alt-del; do
    [ "$(dans systemctl is-enabled $cible.target)" = masked ] || echec "$cible.target n'est pas bloquée"
done
rejouer_sans_changement -e pve_power_limit_sysrq=false
