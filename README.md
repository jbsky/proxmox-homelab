# proxmox-homelab

[![gate](https://github.com/jbsky/proxmox-homelab/actions/workflows/gate.yml/badge.svg)](https://github.com/jbsky/proxmox-homelab/actions/workflows/gate.yml)

Six rôles Ansible pour un Proxmox à la maison. Chacun règle un seul problème.
Tous, sauf `lxc_base`, vérifient eux-mêmes que c'est réglé.

| Rôle | Ce qu'il règle | Machine |
|---|---|---|
| [`pve_power`](roles/pve_power/defaults/main.yml) | une touche de clavier ne peut plus éteindre ni endormir le serveur | Proxmox |
| [`pve_mail`](roles/pve_mail/defaults/main.yml) | les alertes partent avec un expéditeur accepté, et arrivent | Proxmox |
| [`pve_exporter`](roles/pve_exporter/defaults/main.yml) | les mesures de Proxmox arrivent dans Prometheus | Alpine Linux |
| [`pve_backup_mirror`](roles/pve_backup_mirror/defaults/main.yml) | les sauvegardes existent aussi sur une seconde machine | Proxmox |
| [`lxc_base`](roles/lxc_base/defaults/main.yml) | langue, paquets, proxy, certificats et mesures d'un conteneur neuf | LXC Debian |
| [`immich`](roles/immich/defaults/main.yml) | vos photos sur votre serveur, avec ou sans carte graphique | LXC ou VM Debian |

Tous les réglages sont dans le fichier lié à chaque rôle, avec leur explication.

## Installer

Il faut Ansible sur votre poste, et sur chaque machine un accès root par SSH et
Python 3. Alpine ne l'installe pas d'office : `apk add python3`.

```bash
git clone https://github.com/jbsky/proxmox-homelab
cd proxmox-homelab
ansible-galaxy collection install -r requirements.yml
```

Adaptez `inventory.ini`, puis jouez un rôle à la fois. Commencez par regarder,
sans rien changer :

```bash
ansible-playbook site.yml --tags pve_power --check --diff
ansible-playbook site.yml --tags pve_power
```

`--check` marche dès le premier passage pour `pve_power` et `pve_mail`. Les
autres installent des paquets dont Ansible a besoin : jouez-les une fois
avant de vous en servir.

## À savoir avant de lancer

**`pve_power`** laisse passer `reboot` et `shutdown` lancés en root. Seules les
touches, la mise en veille et Ctrl+Alt+Suppr sont bloquées.

**`pve_mail`** envoie un message d'essai à root à chaque passage. Choisissez un
expéditeur que votre serveur a le droit d'utiliser :

```bash
ansible-playbook site.yml --tags pve_mail -e pve_mail_from=alertes@exemple.fr
```

**`pve_exporter`** a besoin d'un compte Proxmox en lecture seule. Sur le serveur :

```bash
pveum user add pve-exporter@pve --password 'un-mot-de-passe-long'
pveum acl modify / --users pve-exporter@pve --roles PVEAuditor
```

Rangez ce mot de passe, chiffré, dans un fichier que Git ignore :

```bash
mkdir -p group_vars
ansible-vault create group_vars/pve_exporter.yml
```

```yaml
pve_exporter_pve_password: un-mot-de-passe-long
pve_exporter_check_target: pve.exemple.fr
pve_exporter_pve_verify_ssl: false   # certificat auto-signé d'une installation neuve
```

Puis lancez le rôle avec `--ask-vault-pass`. Il finit par une vraie question à
Proxmox, et échoue si aucune mesure ne revient.

Le port 9221 n'a pas d'authentification : ne l'ouvrez qu'à votre Prometheus.

**`pve_backup_mirror`** copie chaque nuit les sauvegardes sur un NAS ou un autre
serveur, par SSH. Ce qui disparaît de Proxmox disparaît aussi de la copie : elle
protège d'un disque ou d'un serveur perdu, pas d'une sauvegarde effacée par erreur.

Il faut rsync sur la seconde machine, et assez de place pour garder un moment les
anciennes et les nouvelles sauvegardes : rien n'est effacé avant la fin de la copie.

Créez-y le fichier témoin, sur le bon disque :

```bash
touch /mnt/sauvegardes/.miroir-proxmox
```

Si ce dossier n'est pas lui-même un point de montage, donnez aussi
`pve_backup_mirror_mount`. Lancez ensuite le rôle. La première fois, il échoue exprès et affiche la clé
publique à autoriser sur la seconde machine. Ajoutez-la, puis relancez :

```bash
ansible-playbook site.yml --tags pve_backup_mirror \
  -e pve_backup_mirror_host=nas.exemple.fr -e pve_backup_mirror_dest=/mnt/sauvegardes
```

Lancez une première copie à la main avec `pve-backup-mirror`, et **restaurez une
machine depuis la copie** avant de compter dessus.

**`lxc_base`** garde SSH ouvert. Vous pouvez le couper et passer par Proxmox
(connexion `community.proxmox.proxmox_pct_remote`), mais le rôle refuse de le
faire s'il est lui-même connecté par SSH.

**`immich`** installe Podman, puis [Immich](https://immich.app), et attend qu'il
réponde. Il faut Debian 13 ou plus récent et 6 Go de mémoire. Montez d'abord le
disque des photos sur `/mnt/immich`. Dans un conteneur LXC, activez l'option
`nesting`.

Podman vient de Debian : pas de dépôt à ajouter, pas de démon. Chaque conteneur est
un service comme un autre (`systemctl status immich-server`,
`journalctl -u immich-server`). L'équipe d'Immich, elle, recommande
Docker Compose dans une machine virtuelle : avant une version majeure, comparez
[son fichier](https://github.com/immich-app/immich/releases/latest/download/docker-compose.yml)
avec `roles/immich/vars/main.yml`.

Rangez le mot de passe de la base, des lettres et des chiffres seulement :

```bash
ansible-vault create group_vars/immich.yml
```

```yaml
immich_db_password: UnMotDePasseLong
```

```bash
ansible-playbook site.yml --tags immich --ask-vault-pass
```

Immich répond ensuite sur le port 2283. À la première photo, il télécharge 2 Go de
modèles pour la reconnaissance d'images. Si une recherche faite trop tôt reste en
erreur, redémarrez ce service : `systemctl restart immich-machine-learning`.

Trois options, éteintes au départ :

- **une base PostgreSQL déjà installée** : `immich_db_hostname`. Elle a besoin de
  l'extension VectorChord ;
- **une carte NVIDIA** : `immich_nvidia_enabled: true`. Le pilote doit être installé
  sur Proxmox et la carte donnée au conteneur, comme dans
  [cet article](https://www.jbsky.fr/immich-lxc-gpu-nvidia-proxmox/) ;
- **un nginx devant**, sur le port 80 : `immich_nginx_server_name`. Il n'ajoute pas
  HTTPS.

Le rôle n'est pas fait pour reprendre un Immich déjà installé. Et il ne sauvegarde
rien : pensez aux photos **et** à la base.

## La gate

```bash
sh gate.sh
```

Elle démarre six machines d'essai dans Docker (sans privilège), joue chaque
rôle, vérifie le résultat, le rejoue pour s'assurer que rien ne change, puis
efface tout. Il faut Docker 28 ou plus récent, Ansible et OpenSSL.

Un vrai Immich demande une vraie machine. Créez un conteneur LXC jetable, puis :

```bash
sh sondes/reel/immich.sh 192.0.2.10
```

Les garanties, et **ce que la gate ne prouve pas**, sont dans [`SPEC.md`](SPEC.md).
La méthode est expliquée dans
[cet article](https://www.jbsky.fr/homelab-methode-tester-avant-changer/).

## Licence

Apache 2.0, voir [`LICENSE`](LICENSE).
