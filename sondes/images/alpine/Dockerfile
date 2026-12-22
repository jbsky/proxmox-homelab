# Une Alpine avec OpenRC, pour jouer pve_exporter.
FROM alpine:3.24
RUN apk add --no-cache openrc python3 py3-pip py3-packaging curl openssl \
 && mkdir -p /run/openrc \
 && touch /run/openrc/softlevel \
 && echo 'rc_provide="net"' >> /etc/rc.conf
CMD ["sleep", "infinity"]
