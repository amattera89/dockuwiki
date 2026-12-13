# syntax=docker/dockerfile:1.7
ARG PHP_IMAGE=php:8.4.27-fpm-trixie
FROM ${PHP_IMAGE}

ARG DOKUWIKI_VERSION=2026-07-14c
ARG DOKUWIKI_SHA256=7e9b4dcb5ecb91a57f71b9b77dcec7bcf929959881464796611349ed1d183176

LABEL org.opencontainers.image.title="DockuWiki" \
      org.opencontainers.image.description="DokuWiki with Nginx, PHP-FPM and Git backups" \
      org.opencontainers.image.version="${DOKUWIKI_VERSION}" \
      org.opencontainers.image.licenses="GPL-2.0-only"

ENV DOKUWIKI_VERSION="${DOKUWIKI_VERSION}" \
    WIKI_HOME=/home/wiki \
    WIKI_ROOT=/home/wiki/web

RUN set -eux; \
    apt-get update; \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y; \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates curl git nginx openssh-client supervisor \
        libfreetype6 libicu76 libjpeg62-turbo libonig5 libpng16-16t64 libwebp7 \
        libfreetype6-dev libicu-dev libjpeg62-turbo-dev libonig-dev libpng-dev libwebp-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" gd intl mbstring; \
    apt-mark manual \
        ca-certificates curl git nginx openssh-client supervisor \
        libfreetype6 libicu76 libjpeg62-turbo libonig5 libpng16-16t64 libwebp7; \
    DEBIAN_FRONTEND=noninteractive apt-get purge -y --auto-remove \
        autoconf dpkg-dev file g++ gcc libc6-dev linux-libc-dev make pkg-config re2c \
        libfreetype6-dev libicu-dev libjpeg62-turbo-dev libonig-dev libpng-dev libwebp-dev; \
    php -m | grep -Fx gd; \
    php -m | grep -Fx intl; \
    php -m | grep -Fx mbstring; \
    if ldd "$(php -r 'echo ini_get("extension_dir");')"/*.so | grep -q 'not found'; then \
        echo 'A PHP extension has an unresolved runtime dependency' >&2; \
        exit 1; \
    fi; \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/* /etc/nginx/sites-enabled/*; \
    groupadd --gid 10001 wiki; \
    useradd --uid 10001 --gid 10001 --create-home --home-dir /home/wiki --shell /bin/sh wiki; \
    mkdir -p /home/wiki/web /opt/dokuwiki /tmp/nginx/client_body /tmp/nginx/proxy \
        /tmp/nginx/fastcgi /tmp/nginx/uwsgi /tmp/nginx/scgi /tmp/supervisor; \
    curl --fail --location --show-error --retry 3 \
      --output /opt/dokuwiki/dokuwiki.tgz \
      "https://github.com/dokuwiki/dokuwiki/releases/download/release-${DOKUWIKI_VERSION}/dokuwiki-${DOKUWIKI_VERSION}.tgz"; \
    echo "${DOKUWIKI_SHA256}  /opt/dokuwiki/dokuwiki.tgz" | sha256sum --check --strict; \
    chown -R wiki:wiki /home/wiki /tmp/nginx /tmp/supervisor

COPY php.ini /usr/local/etc/php/conf.d/zz-dockuwiki.ini
COPY php-fpm-pool.conf /usr/local/etc/php-fpm.d/zz-dockuwiki.conf
COPY nginx.conf /etc/nginx/nginx.conf
COPY dokuwiki.conf /etc/nginx/conf.d/dokuwiki.conf
COPY supervisord.conf /etc/supervisor/supervisord.conf
COPY --chown=wiki:wiki wiki_home/ /home/wiki/

RUN set -eux; \
    rm -f /usr/local/etc/php-fpm.d/www.conf; \
    chmod 0755 /home/wiki/*.sh /home/wiki/supervisor_fatal_exit.py; \
    chmod 0644 /home/wiki/gitignore /opt/dokuwiki/dokuwiki.tgz

USER 10001:10001
WORKDIR /home/wiki
EXPOSE 3000
VOLUME ["/home/wiki/web", "/home/wiki/.ssh"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
  CMD curl --fail --silent --show-error http://127.0.0.1:3000/healthz || exit 1

ENTRYPOINT ["/home/wiki/start.sh"]
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/supervisord.conf"]
