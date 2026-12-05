#!/bin/sh
# Fail the image build if the Disable Blocking menu still offers an
# indefinite disable, or if the admin script can still post one.
# Pass the admin web root as $1 (default: the path inside the Pi-hole image).

set -eu

admin_root="${1:-/var/www/html/admin}"
sidebar="${admin_root}/scripts/lua/sidebar.lp"
footer="${admin_root}/scripts/js/footer.js"

fail() {
    echo "no-indefinite-disable check failed: $*" >&2
    exit 1
}

[ -f "$sidebar" ] || fail "missing ${sidebar}"
[ -f "$footer" ] || fail "missing ${footer}"

if grep -q 'pihole-disable-indefinitely' "$sidebar"; then
    fail "sidebar still has the Indefinitely action"
fi
if grep -q 'fa-infinity' "$sidebar"; then
    fail "sidebar still has the Indefinitely icon"
fi
if grep -q 'Indefinitely' "$sidebar"; then
    fail "sidebar still shows Indefinitely"
fi

for id in pihole-disable-10s pihole-disable-30s pihole-disable-5m pihole-disable-cst; do
    grep -q "id=\"${id}\"" "$sidebar" || fail "sidebar is missing ${id}"
done
grep -q 'For 10 seconds' "$sidebar" || fail "sidebar is missing For 10 seconds"
grep -q 'For 30 seconds' "$sidebar" || fail "sidebar is missing For 30 seconds"
grep -q 'For 5 minutes' "$sidebar" || fail "sidebar is missing For 5 minutes"
grep -q 'Custom time' "$sidebar" || fail "sidebar is missing Custom time"

if grep -q 'pihole-disable-indefinitely' "$footer"; then
    fail "footer.js still binds the Indefinitely action"
fi
grep -q 'Blocking can only be disabled for a limited time.' "$footer" \
    || fail "footer.js is missing the no-timer guard"
grep -q 'pihole-disable-10s' "$footer" || fail "footer.js is missing the 10 second handler"
grep -q 'pihole-disable-30s' "$footer" || fail "footer.js is missing the 30 second handler"
grep -q 'pihole-disable-5m' "$footer" || fail "footer.js is missing the 5 minute handler"
grep -q 'pihole-disable-custom' "$footer" || fail "footer.js is missing the custom time handler"
grep -q 'piholeChange("enable", "")' "$footer" || fail "footer.js is missing the enable handler"

# The guard has to run before the request is sent. Match the assignment, not
# the comment, so a stray copy of the alert text does not pass the check.
guard_line=$(grep -n 'const disableSeconds = Number.parseInt(duration, 10);' "$footer" | head -n 1 | cut -d: -f1)
request_line=$(grep -n 'fa fa-spinner fa-spin' "$footer" | head -n 1 | cut -d: -f1)
[ -n "$guard_line" ] || fail "footer.js is missing the disableSeconds guard"
[ -n "$request_line" ] || fail "footer.js is missing the blocking request"
if [ "$guard_line" -ge "$request_line" ]; then
    fail "guard is not before the blocking request"
fi

echo "no-indefinite-disable check passed"
