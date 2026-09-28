# syntax=docker/dockerfile:1
# Stand-in for the VPS nginx: TLS termination + security headers + reverse proxy to Java.
FROM nginx:stable-alpine

# openssl: generate the self-signed origin cert, like deploy/bootstrap-server.sh does.
RUN apk add --no-cache openssl \
 && rm -f /etc/nginx/conf.d/default.conf \
 && mkdir -p /etc/nginx/snippets /etc/ssl/cf

COPY --chmod=755 05-selfsigned-cert.sh /docker-entrypoint.d/05-selfsigned-cert.sh
# Strip CRLF in case the file was checked out on Windows (git autocrlf).
RUN sed -i 's/\r$//' /docker-entrypoint.d/05-selfsigned-cert.sh
# Rendered by the stock entrypoint (envsubst) into /etc/nginx/conf.d/portfolio.conf
COPY templates/ /etc/nginx/templates/
