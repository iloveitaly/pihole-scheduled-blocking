#!/usr/bin/env bash

set -euo pipefail

echo "######### Starting Scheduled Blocking Install #########"

# tasker (gronx) is baked into the image at build time
if [[ ! -x /usr/local/bin/tasker ]]; then
  echo "ERROR: /usr/local/bin/tasker is missing" >&2
  exit 1
fi

# https://github.com/blocklistproject/Lists
# it's hard to tell how many uniques are across these lists, but it doesn't hurt to include them all
blocklists=(
  https://blocklistproject.github.io/Lists/porn.txt
  https://blocklistproject.github.io/Lists/ads.txt
  https://blocklistproject.github.io/Lists/malware.txt
  https://blocklistproject.github.io/Lists/tiktok.txt
  https://blocklistproject.github.io/Lists/tracking.txt
  http://sbc.io/hosts/alternates/gambling-porn/hosts
)

# /etc/pihole/adlists.list isn't used anymore: https://discourse.pi-hole.net/t/adding-blocklist-urls-to-the-gravity-db-from-the-command-line/49694
# we need to insert additional blocklists directly into the DB
for blocklist in "${blocklists[@]}"; do
  pihole-FTL sqlite3 /etc/pihole/gravity.db \
    "INSERT OR IGNORE INTO adlist (address, enabled) VALUES ('$blocklist', 1);"
done

cd /home/pihole/scheduled-blocking

# filter out all comments and blank lines in the whitelist file
# quote each domain so wildcard entries like *.sentry.io are not glob-expanded
#
# v6 list.sh (see `pihole allow --help` / `pihole --allow-wild --help`):
#   pihole allow              exact allow
#   pihole --allow-wild       wildcard allow, stored as the regex (\.|^)domain$
#   pihole --wild             wildcard deny
# `pihole allow --wild` is parsed as allow and then --wild, and --wild
# overwrites the target to a regex deny. --allow-wild also wraps the domain
# itself, so a leading "*." must be stripped or it is baked into the regex.
while IFS= read -r domain; do
  if [[ "$domain" == \*.* ]]; then
    # Drop the regex deny older install.sh revisions stored for this entry.
    pihole --wild -d "$domain"
    pihole --allow-wild "${domain#\*.}" --comment "from explicit allowlist"
  elif [[ "$domain" == *"*"* ]]; then
    echo "allowlist entry is not an exact domain or a *.domain wildcard: $domain" >&2
    exit 1
  else
    pihole allow "$domain" --comment "from explicit allowlist"
  fi
  sleep 1
done < <(grep -v '^#' ./allowlist | grep -v '^$')

# allowlist-regex is separate from allowlist. --allow-wild stores (\.|^)domain$
# and does not accept these POSIX patterns.
while IFS= read -r pattern; do
  pihole --allow-regex "$pattern" --comment "from allowlist-regex" \
    || echo "allowlist-regex already present or rejected: $pattern"
  sleep 1
done < <(grep -v '^#' ./allowlist-regex | grep -v '^$')

# Pi-hole's cron daemon supports reading from /etc/cron.d
# the /proc redirect ensures that cron job output goes right to stdout
mkdir -p /etc/cron.d
cat <<EOF >/etc/cron.d/scheduled-block
$BLOCK_TIME /home/pihole/scheduled-blocking/block.sh
$ALLOW_TIME /home/pihole/scheduled-blocking/allow.sh
$ENABLE_BLOCKING_TIME /home/pihole/scheduled-blocking/enable-blocking.sh
EOF

# set upstream DNS servers to Quad9 and CF as secondary
# do NOT set ECS since that can expose your IP address to DNS servers (can impact scraping and reduce privacy)

# why not use? `pihole-FTL --config dns.upstreams '[ "9.9.9.9", "1.0.0.1" ]'`
# without strict-order, which DNS server is used is effectively random!
# https://discourse.pi-hole.net/t/fallback-secondary-upstream-dns/33753/3
#
# Pi-hole v5's `pihole -a setdns "" ""` is gone (`pihole -a` only prints help).
# v6 keeps upstreams in pihole.toml. The docker entrypoint defaults an empty
# list to Google (8.8.8.8, 8.8.4.4), and v6 does not load /etc/dnsmasq.d unless
# misc.etc_dnsmasq_d is true (the default is false). Write the strict-order
# file first, then enable the directory and clear FTL's own upstreams so the
# only server= lines are Quad9 primary and Cloudflare secondary.
# `pihole-FTL --config` restarts the embedded resolver in-process.

# the order of the file below used to be reversed, but it looks like it properly respects the top-to-bottom ordering now

mkdir -p /etc/dnsmasq.d
cat <<EOF >/etc/dnsmasq.d/02-strict.conf
strict-order
# IPv6 upstream servers are commented out because IPv6 is not used/routed on the local network.
# With strict-order, unreachable IPv6 resolvers cause connection error warnings on every query before falling back to IPv4.
# server=2620:fe::fe
server=9.9.9.9
# server=2606:4700:4700::1001
server=1.0.0.1
EOF

if [[ "$(pihole-FTL --config misc.etc_dnsmasq_d)" != "true" ]]; then
  pihole-FTL --config misc.etc_dnsmasq_d true
fi

if [[ "$(pihole-FTL --config dns.upstreams)" != "[]" ]]; then
  if [[ -n "${FTLCONF_dns_upstreams:-}" ]]; then
    echo "WARNING: FTLCONF_dns_upstreams is set in the environment; leaving dns.upstreams unchanged (unset FTLCONF_dns_upstreams to use strict-order upstreams from /etc/dnsmasq.d/02-strict.conf)" >&2
  else
    pihole-FTL --config dns.upstreams '[]'
  fi
fi

# update all lists
pihole -g

# nohup to keep it running after the install script ends
nohup /usr/local/bin/tasker -file /etc/cron.d/scheduled-block &

echo "######### Scheduled Blocking Install Complete #########"