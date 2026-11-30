# syntax=docker/dockerfile:1
# Stand-in for the VPS nginx: TLS termination + security headers + reverse proxy to Java,
# plus the forefront/unpaid maintenance switch from apps/deploy/ (docs/MAINTENANCE.md).
FROM nginx:stable-alpine

# openssl: generate the self-signed origin cert, like deploy/bootstrap-server.sh does.
RUN apk add --no-cache openssl \
 && rm -f /etc/nginx/conf.d/default.conf \
 && mkdir -p /etc/nginx/snippets /etc/ssl/cf /var/www/forefront /var/www/unpaid \
 && ln -s /etc/nginx/conf.d/portfolio-proxy.snippet /etc/nginx/snippets/portfolio-proxy.conf

COPY --chmod=755 05-selfsigned-cert.sh /docker-entrypoint.d/05-selfsigned-cert.sh
COPY --chmod=755 25-site-mode.sh /docker-entrypoint.d/25-site-mode.sh
COPY --chmod=755 portfolio-site-mode.sh /usr/local/sbin/portfolio-site-mode
# Strip CRLF in case the files were checked out on Windows (git autocrlf).
RUN sed -i 's/\r$//' /docker-entrypoint.d/05-selfsigned-cert.sh \
      /docker-entrypoint.d/25-site-mode.sh /usr/local/sbin/portfolio-site-mode
# Rendered by the stock entrypoint (envsubst) into /etc/nginx/conf.d/
COPY templates/ /etc/nginx/templates/
