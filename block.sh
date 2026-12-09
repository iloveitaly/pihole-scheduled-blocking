#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")"

echo "Running block.sh"

blockDomains=$(<./blocklist)  # one domain per line, no comments; "=domain" = exact match only

for domain in ${blockDomains[@]}; do
  if [[ "$domain" == =* ]]; then
    # "=domain" is an exact block: subdomains are not affected
    pihole deny "${domain#=}" --comment "blocked by cron"
  else
    pihole --wild "$domain" --comment "blocked by cron"
  fi
  sleep 3
done
