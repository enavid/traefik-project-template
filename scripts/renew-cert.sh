#!/bin/bash
# =========================================================
# renew-cert.sh - Manually trigger certificate renewal
#
# Set up with cron for automatic renewal:
#   crontab -e
#   0 3 * * * /path/to/traefik-template/scripts/renew-cert.sh >> /var/log/cert-renew.log 2>&1
# =========================================================

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting certificate renewal..."

cd "$PROJECT_DIR" || exit 1

docker compose run --rm certbot renew --webroot --webroot-path=/var/www/certbot --quiet

RESULT=$?

if [ $RESULT -eq 0 ]; then
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Renewal successful. Reloading Traefik..."
  # Traefik auto-detects cert changes, but we send HUP to be safe
  docker compose exec traefik kill -HUP 1 2>/dev/null || true
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Done."
else
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] Renewal failed with exit code: $RESULT"
  exit $RESULT
fi
