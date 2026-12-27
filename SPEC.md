# Ce que ces rôles doivent garantir

Une phrase par garantie, une sonde par rôle. Rejouer un rôle ne change rien. Pour
`pve_power` et `pve_mail`, `--check` annonce les changements sans rien modifier.

## `pve_power` (`sondes/pve_power.sh`)

- [x] Aucune touche ne peut éteindre, redémarrer ou endormir le serveur.
- [x] Ctrl+Alt+Suppr est sans effet.

## `pve_mail` (`sondes/pve_mail.sh`)

- [x] Une alerte envoyée à root arrive au relais avec l'expéditeur choisi.
- [x] Si le relais refuse le message, le rôle échoue et le dit.

## `pve_exporter` (`sondes/pve_exporter.sh`)

- [x] Les mesures de Proxmox sont servies sur le port choisi.
- [x] Un mauvais mot de passe, un certificat refusé ou une adresse oubliée font
      échouer le rôle, qui dit pourquoi.
- [x] Le service se répare après un changement de version de Python.

## `pve_backup_mirror` (`sondes/pve_backup_mirror.sh`)

- [x] Chaque sauvegarde arrive sur la seconde machine, et en revient identique.
- [x] Une sauvegarde retirée de Proxmox est retirée de la copie.
- [x] Si le disque de départ n'est pas monté, ou si un dossier est vide, rien
      n'est effacé sur la copie et le script le dit.
- [x] Si le disque d'arrivée n'est pas monté, ou n'est pas le bon, rien n'y est
      écrit et le script le dit.
- [x] Rien n'est planifié tant que la seconde machine n'est pas prête : clé, disque,
      droit d'écrire et rsync.
- [x] Deux passages ne se mélangent jamais.

## `lxc_base` (`sondes/lxc_base.sh`)

- [x] La langue, les paquets, le proxy et l'autorité de certification sont en place.
- [x] SSH reste ouvert, sauf demande explicite.
- [x] Un rôle joué par SSH refuse de couper SSH.
- [x] Les mesures de la machine sont servies à Prometheus, si on le demande.

## `immich` (`sondes/immich.sh`, puis `sondes/reel/immich.sh` à la main)

- [x] Immich répond, avec sa propre base ou avec une base installée à part.
- [x] Chaque conteneur est un service, qui démarre avec la machine et se relance.
- [x] Un mot de passe oublié, ou contenant autre chose que des lettres et des
      chiffres, arrête le rôle avant tout changement.
- [x] Si Immich ne répond pas, le rôle échoue et montre son journal.
- [x] Les mots de passe ne sont lisibles que par root, et jamais affichés.
- [x] La carte graphique, le proxy et nginx ne sont installés que sur demande.

## Ce que la gate ne prouve pas

- `immich` : un vrai Podman ne peut pas tourner dans une machine d'essai. La gate
  s'arrête aux services systemd, avec un faux Podman et une fausse carte. Le reste se
  vérifie à la main, sur un conteneur LXC jetable, avec `sondes/reel/immich.sh` : une
  photo envoyée puis retrouvée par sa description, le redémarrage de la machine, une
  base à part, un mauvais mot de passe. La carte graphique n'est essayée nulle part.
- `pve_power` : le réglage SysRq du noyau. Les machines d'essai partagent le noyau
  de l'hôte, y toucher changerait la machine qui lance la gate. Le rôle le relit
  lui-même sur le vrai serveur.
- `pve_mail` et `pve_exporter` : l'essai se fait contre un faux Proxmox et un faux
  relais, réduits à ce que les rôles utilisent.
- `pve_backup_mirror` : une copie qui ne part jamais (serveur éteint, cron arrêté)
  n'envoie aucune alerte. Surveillez aussi la date de la dernière sauvegarde copiée.
- La gate n'a pas de vrai Proxmox. `pve_power` et `pve_mail` ont aussi été joués
  sur un vrai serveur, avec `--check` seulement.
