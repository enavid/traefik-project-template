#!/bin/bash
# =========================================================
# init-cert.sh - Obtain initial SSL certificate
#
# Usage:
#   chmod +x scripts/init-cert.sh
#   ./scripts/init-cert.sh yourdomain.com
#
# Email is read from .env (CERTBOT_EMAIL)
# =========================================================

DOMAIN=$1

if [ -z "$DOMAIN" ]; then
  echo "Usage: $0 <domain>"
  echo "Example: $0 chat.example.com"
  exit 1
fi

# Load email from .env
if [ -f .env ]; then
  export "$(grep -v '^#' .env | xargs)"
fi

EMAIL="${CERTBOT_EMAIL:-}"

if [ -z "$EMAIL" ]; then
  echo "Error: CERTBOT_EMAIL is not set in .env"
  exit 1
fi

echo ">>> Domain : $DOMAIN"
echo ">>> Email  : $EMAIL"
echo ">>> Running dry-run first..."

docker compose run --rm certbot certonly \
  --webroot \
  --webroot-path=/var/www/certbot \
  --email "$EMAIL" \
  --agree-tos \
  --no-eff-email \
  --domain "$DOMAIN" \
  --dry-run

echo ""
echo ">>> Dry run successful. Press Enter to issue the real certificate, or Ctrl+C to cancel."
read -r

docker compose run --rm certbot certonly \
  --webroot \
  --webroot-path=/var/www/certbot \
  --email "$EMAIL" \
  --agree-tos \
  --no-eff-email \
  --domain "$DOMAIN"

echo ""
echo ">>> Certificate saved to: ./certbot/conf/live/$DOMAIN/"
echo ">>> Copy to certs folder:"
echo "    cp ./certbot/conf/live/$DOMAIN/fullchain.pem ./certs/"
echo "    cp ./certbot/conf/live/$DOMAIN/privkey.pem ./certs/"
