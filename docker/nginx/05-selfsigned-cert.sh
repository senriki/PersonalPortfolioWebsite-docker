#!/bin/sh
# Same idea as deploy/bootstrap-server.sh: create /etc/ssl/cf/<domain>.pem/.key once.
# Stored in a named volume, so it survives container recreation.
set -eu

CERT="/etc/ssl/cf/${PROD_DOMAIN}.pem"
KEY="/etc/ssl/cf/${PROD_DOMAIN}.key"

if [ ! -f "$CERT" ] || [ ! -f "$KEY" ]; then
  echo "05-selfsigned-cert: generating self-signed cert for ${PROD_DOMAIN}"
  openssl req -x509 -nodes -days 825 -newkey rsa:2048 \
    -keyout "$KEY" -out "$CERT" \
    -subj "/CN=${PROD_DOMAIN}" \
    -addext "subjectAltName=DNS:${PROD_DOMAIN},DNS:localhost,IP:127.0.0.1" 2>/dev/null
  chmod 600 "$KEY"
fi
