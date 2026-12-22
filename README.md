# proxmox-homelab

[![gate](https://github.com/jbsky/proxmox-homelab/actions/workflows/gate.yml/badge.svg)](https://github.com/jbsky/proxmox-homelab/actions/workflows/gate.yml)

Cinq rôles Ansible pour un Proxmox à la maison. Chacun règle un seul problème.
Les quatre qui concernent Proxmox vérifient eux-mêmes que c'est réglé.

| Rôle | Ce qu'il règle | Machine |
|---|---|---|
| [`pve_power`](roles/pve_power/defaults/main.yml) | une touche de clavier ne peut plus éteindre ni endormir le serveur | Proxmox |
| [`pve_mail`](roles/pve_mail/defaults/main.yml) | les alertes partent avec un expéditeur accepté, et arrivent | Proxmox |
| [`pve_exporter`](roles/pve_exporter/defaults/main.yml) | les mesures de Proxmox arrivent dans Prometheus | Alpine Linux |
| [`pve_backup_mirror`](roles/pve_backup_mirror/defaults/main.yml) | les sauvegardes existent aussi sur une seconde machine | Proxmox |
| [`lxc_base`](roles/lxc_base/defaults/main.yml) | langue, paquets, proxy, certificats et mesures d'un conteneur neuf | LXC Debian |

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

## La gate

```bash
sh gate.sh
```

Elle démarre cinq machines d'essai dans Docker (sans privilège), joue chaque
rôle, vérifie le résultat, le rejoue pour s'assurer que rien ne change, puis
efface tout. Il faut Docker 28 ou plus récent, Ansible et OpenSSL.

Les garanties, et **ce que la gate ne prouve pas**, sont dans [`SPEC.md`](SPEC.md).
La méthode est expliquée dans
[cet article](https://www.jbsky.fr/homelab-methode-tester-avant-changer/).

## Licence

Apache 2.0, voir [`LICENSE`](LICENSE).
