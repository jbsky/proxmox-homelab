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

## `lxc_base` (`sondes/lxc_base.sh`)

- [x] La langue, les paquets, le proxy et l'autorité de certification sont en place.
- [x] SSH reste ouvert, sauf demande explicite.
- [x] Un rôle joué par SSH refuse de couper SSH.
- [x] Les mesures de la machine sont servies à Prometheus, si on le demande.

## Ce que la gate ne prouve pas

- `pve_power` : le réglage SysRq du noyau. Les machines d'essai partagent le noyau
  de l'hôte, y toucher changerait la machine qui lance la gate. Le rôle le relit
  lui-même sur le vrai serveur.
- `pve_mail` et `pve_exporter` : l'essai se fait contre un faux Proxmox et un faux
  relais, réduits à ce que les rôles utilisent.
