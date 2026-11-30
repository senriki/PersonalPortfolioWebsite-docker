#!/bin/sh
# Runs after 20-envsubst-on-templates.sh, which renders the proxy snippet.
# Point portfolio-location.conf at the start-up mode (PROD_NGINX_MODE, default app).
# The symlink lives in the container, so recreating it resets to this mode.
set -eu
exec /usr/local/sbin/portfolio-site-mode "${PROD_NGINX_MODE:-app}" --no-reload
