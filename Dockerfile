FROM pihole/pihole:latest

LABEL maintainer="Michael Bianco <mike@mikebian.co>"
LABEL org.opencontainers.image.source=https://github.com/iloveitaly/pihole-scheduled-blocking

# install nano so we can edit stuff in the container to debug
# patch so we can inject patches to the install and other scripts causing us issues
RUN apk update && \
  apk add --no-cache nano patch

RUN mkdir -p /home/pihole/scheduled-blocking
COPY . /home/pihole/scheduled-blocking/

ENV BLOCK_TIME="0 20 * * *"
ENV ALLOW_TIME="0 8 * * *"
ENV ENABLE_BLOCKING_TIME="0 0 * * *"

# https://github.com/pi-hole/pi-hole/issues/6357
# Apply patches to modify pihole scripts
RUN patch /usr/bin/start.sh < /home/pihole/scheduled-blocking/patches/start.patch

# Remove "Indefinitely" from the web admin Disable Blocking menu.
# A missing or non-positive timer is the same no-timer API request, including
# Custom time of 0, so footer.js refuses that before it is posted.
# --fuzz=0 fails this build when those upstream lines no longer match, and the
# verify script fails it if Indefinitely is still present afterwards.
# Written against the web files in pihole/pihole:2026.11.0 (web interface v6.6.1).
RUN patch --batch --forward --fuzz=0 \
        /var/www/html/admin/scripts/lua/sidebar.lp \
        < /home/pihole/scheduled-blocking/patches/sidebar.lp.patch \
    && patch --batch --forward --fuzz=0 \
        /var/www/html/admin/scripts/js/footer.js \
        < /home/pihole/scheduled-blocking/patches/footer.js.patch \
    && sh /home/pihole/scheduled-blocking/patches/verify-no-indefinite-disable.sh
