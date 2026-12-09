#!/bin/bash

set -euo pipefail

cd "$(dirname "$0")"

echo "Running allow.sh"

blockDomains=$(<./blocklist)

for domain in ${blockDomains[@]}; do
  if [[ "$domain" == =* ]]; then
    pihole deny -d "${domain#=}"
  else
    pihole --wild -d "$domain"
  fi
  sleep 1
done
