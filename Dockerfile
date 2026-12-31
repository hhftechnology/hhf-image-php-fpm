FROM php:8.6-fpm-alpine@sha256:c4b07d9447585a52c9a8436ef86b416be68c9ba69cc6cfc174ad5a274be76499
USER root
RUN set -eux; addgroup -g 1000 hhf; adduser -D -H -u 1000 -G hhf -s /sbin/nologin hhf; mkdir -p /home/hhf /work; chown 1000:1000 /home/hhf /work; chmod 0755 /home/hhf /work
COPY hhf-security.ini /usr/local/etc/php/conf.d/zz-hhf-security.ini
COPY hhf-fpm.conf /usr/local/etc/hhf-fpm.conf
ENV HOME=/home/hhf
WORKDIR /work
USER 1000:1000
ENTRYPOINT ["php-fpm","--nodaemonize","--fpm-config","/usr/local/etc/hhf-fpm.conf"]
HEALTHCHECK NONE
LABEL org.opencontainers.image.vendor="HHF Technology" org.opencontainers.image.title="HHF independent Rootless FastCGI via explicit Unix socket"
