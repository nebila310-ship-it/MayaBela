#!/usr/bin/env bash
# Run from anywhere: ./site/deploy.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
test -f site/index.html || { echo "site/index.html missing"; exit 1; }
echo "Folder: $ROOT/site"
echo "Project: majobridge-smartschool"
echo "Host: https://smartschool.majobridge.com"
npx --yes wrangler@4 whoami || npx --yes wrangler@4 login
npx --yes wrangler@4 pages deploy "$ROOT/site" --project-name=majobridge-smartschool --commit-dirty=true
echo "Open https://smartschool.majobridge.com/#about and press Ctrl+Shift+R"
