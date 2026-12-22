# Une Debian avec systemd, pour jouer les rôles comme sur une vraie machine.
FROM debian:13
RUN echo 'postfix postfix/main_mailer_type select Internet Site' | debconf-set-selections \
 && echo 'postfix postfix/mailname string pve.exemple.fr' | debconf-set-selections \
 && apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus python3 postfix curl openssh-server openssl locales rsync cron \
 && apt-get clean
CMD ["/sbin/init"]
