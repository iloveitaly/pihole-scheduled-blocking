#!/usr/bin/env bash

set -euo pipefail

echo "Installing tasker (gronx) via official install script..."

# --yes is required since this runs non-interactively during image build
curl -sS https://raw.githubusercontent.com/adhocore/gronx/refs/heads/main/install.sh | sh -s -- --yes --bin-dir /usr/local/bin

echo "Tasker installed successfully"
# Verify the binary works
/usr/local/bin/tasker -v
