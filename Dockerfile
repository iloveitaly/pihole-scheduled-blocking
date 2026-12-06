FROM pihole/pihole:latest

LABEL maintainer="Michael Bianco <mike@mikebian.co>"
LABEL org.opencontainers.image.source=https://github.com/iloveitaly/pihole-scheduled-blocking

# nano and patch: edit files while debugging, and apply patches/start.patch.
# setpriv: Pi-hole core v6.6+ drops root with util-linux setpriv
# (--reuid/--regid/--init-groups) in gravity.sh, pihole-FTL-prestart.sh,
# piholeLogFlush.sh, updatecheck.sh, piholeDebug.sh, and piholeCheckout.sh.
# On Alpine the binary is the `setpriv` package (built from util-linux).
# The `util-linux` package is an empty metapackage and does not provide it.
# BusyBox's /bin/setpriv applet rejects those flags
# (`setpriv: unrecognized option: reuid=pihole`), so `pihole -g` aborts and
# start.sh crash-loops. Install util-linux setpriv and fail the build if the
# command still resolves to BusyBox.
RUN apk update && \
  apk add --no-cache nano patch setpriv curl tar gzip && \
  setpriv --version && \
  setpriv --version | grep -q 'util-linux' && \
  setpriv --reuid=pihole --regid=pihole --init-groups -- true

RUN mkdir -p /home/pihole/scheduled-blocking
COPY . /home/pihole/scheduled-blocking/

# Install tasker (gronx) at build time instead of container start so boot
# does not require GitHub access or mutate apk packages at runtime.
RUN bash /home/pihole/scheduled-blocking/install-gronx.sh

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
