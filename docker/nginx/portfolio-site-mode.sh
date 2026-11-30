#!/bin/sh
# Container version of apps/deploy/set-nginx-mode.sh (installed on the VPS as
# /usr/local/sbin/portfolio-site-mode). Same symlink switch and rollback,
# but nginx -s reload instead of systemctl. --no-reload is used at startup.
#
#   portfolio-site-mode app|forefront|unpaid [--no-reload]
set -eu

case "${1:-}" in
  app)       MODE_FILE=proxy ;;
  forefront) MODE_FILE=forefront ;;
  unpaid)    MODE_FILE=unpaid ;;
  *) echo "Usage: portfolio-site-mode app|forefront|unpaid" >&2; exit 2 ;;
esac

SNIPPET_DIR=/etc/nginx/snippets
ACTIVE="$SNIPPET_DIR/portfolio-location.conf"
TARGET="$SNIPPET_DIR/portfolio-$MODE_FILE.conf"

if [ ! -e "$TARGET" ]; then
  echo "Missing nginx location snippet: $TARGET" >&2
  exit 1
fi

PREVIOUS="$(readlink "$ACTIVE" 2>/dev/null || true)"
ln -sfn "$TARGET" "$ACTIVE"

if [ "${2:-}" = "--no-reload" ]; then
  echo "portfolio-site-mode: $1"
  exit 0
fi

if ! nginx -t 2>/dev/null || ! nginx -s reload; then
  [ -n "$PREVIOUS" ] && ln -sfn "$PREVIOUS" "$ACTIVE"
  echo "nginx config test/reload failed; previous mode restored." >&2
  exit 1
fi
echo "Nginx mode set to $1."
