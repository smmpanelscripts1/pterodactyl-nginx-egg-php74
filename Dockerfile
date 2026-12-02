# Legacy PHP 7.4 — separate from main 8.x egg.
# Sury dropped 7.4; use official PHP image + nginx.
FROM php:7.4-fpm-bullseye

LABEL author="Peto" description="Nginx + PHP 7.4 (legacy)"

ARG PHP_VERSION=7.4
ENV DEBIAN_FRONTEND=noninteractive
ENV PHP_VERSION=${PHP_VERSION}

RUN set -eux; \
    # Bullseye security pool often 404s on stale indexes inside old PHP images
    if [ -f /etc/apt/sources.list ]; then \
      sed -i 's|http://deb.debian.org/debian-security|http://archive.debian.org/debian-security|g' /etc/apt/sources.list || true; \
      sed -i 's|http://security.debian.org|http://archive.debian.org/debian-security|g' /etc/apt/sources.list || true; \
      sed -i 's|http://deb.debian.org/debian|http://archive.debian.org/debian|g' /etc/apt/sources.list || true; \
    fi; \
    printf 'Acquire::Check-Valid-Until "false";\n' > /etc/apt/apt.conf.d/99no-check-valid; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        ca-certificates curl wget gnupg2 git unzip \
        nginx \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
        libzip-dev libicu-dev libxml2-dev libpq-dev \
        libonig-dev libssl-dev \
        $PHPIZE_DEPS \
    ; \
    apt-get install -y --no-install-recommends libmagickwand-dev || true; \
    docker-php-ext-configure gd --with-freetype --with-jpeg; \
    docker-php-ext-install -j"$(nproc)" \
        bcmath calendar exif gd intl mysqli opcache pcntl \
        pdo_mysql pdo_pgsql pgsql soap sockets zip \
    ; \
    pecl install redis || true; \
    docker-php-ext-enable redis || true; \
    pecl install imagick || true; \
    docker-php-ext-enable imagick || true; \
    ARCH=$(uname -m); \
    if [ "$ARCH" = "x86_64" ]; then \
      wget -q -O /tmp/cloudflared.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64.deb; \
    elif [ "$ARCH" = "aarch64" ]; then \
      wget -q -O /tmp/cloudflared.deb https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64.deb; \
    else \
      echo "skip cloudflared on $ARCH"; \
    fi; \
    if [ -f /tmp/cloudflared.deb ]; then dpkg -i /tmp/cloudflared.deb || apt-get -f install -y; rm -f /tmp/cloudflared.deb; fi; \
    # Composer 2.2 LTS for PHP 7.4
    wget -q -O /usr/local/bin/composer https://getcomposer.org/download/latest-2.2.x/composer.phar; \
    chmod +x /usr/local/bin/composer; \
    # Compat paths expected by egg start-modules / nginx module
    ln -sf "$(command -v php-fpm)" "/usr/local/bin/php-fpm${PHP_VERSION}"; \
    ln -sf "$(command -v php-fpm)" "/usr/sbin/php-fpm${PHP_VERSION}"; \
    ln -sf "$(command -v php)" "/usr/local/bin/php${PHP_VERSION}"; \
    mkdir -p "/etc/php/${PHP_VERSION}/cli/conf.d" "/etc/php/${PHP_VERSION}/fpm/conf.d"; \
    for ini in /usr/local/etc/php/conf.d/*.ini; do \
      [ -e "$ini" ] || continue; \
      ln -sf "$ini" "/etc/php/${PHP_VERSION}/cli/conf.d/$(basename "$ini")"; \
      ln -sf "$ini" "/etc/php/${PHP_VERSION}/fpm/conf.d/$(basename "$ini")"; \
    done; \
    rm -rf /var/lib/apt/lists/*

# ionCube (optional)
RUN set -eux; \
    ARCH=$(uname -m); \
    if [ "$ARCH" = "x86_64" ]; then IONCUBE_ARCH=x86-64; \
    elif [ "$ARCH" = "aarch64" ]; then IONCUBE_ARCH=aarch64; \
    else echo "ionCube skip"; exit 0; fi; \
    cd /tmp; \
    wget -q -O ioncube.tar.gz "https://downloads.ioncube.com/loader_downloads/ioncube_loaders_lin_${IONCUBE_ARCH}.tar.gz" || exit 0; \
    tar xzf ioncube.tar.gz; \
    EXT_DIR=$(php-config --extension-dir); \
    if [ -f "ioncube/ioncube_loader_lin_${PHP_VERSION}.so" ]; then \
      cp "ioncube/ioncube_loader_lin_${PHP_VERSION}.so" "$EXT_DIR/"; \
      echo "zend_extension=${EXT_DIR}/ioncube_loader_lin_${PHP_VERSION}.so" > /usr/local/etc/php/conf.d/00-ioncube.ini; \
      echo "ionCube OK"; \
    fi; \
    rm -rf /tmp/ioncube*

RUN id container >/dev/null 2>&1 || useradd -m -d /home/container/ -s /bin/bash container; \
    echo "USER=container" >> /etc/environment; \
    echo "HOME=/home/container" >> /etc/environment

WORKDIR /home/container
STOPSIGNAL SIGINT

COPY ./entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

CMD ["/entrypoint.sh"]
