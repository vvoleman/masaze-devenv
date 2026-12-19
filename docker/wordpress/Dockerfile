ARG PHP_VERSION=8.4
FROM wordpress:php${PHP_VERSION}-apache

# Xdebug (výchozí vypnutý přes XDEBUG_MODE=off) + WP-CLI v témže kontejneru.
RUN pecl install xdebug \
 && docker-php-ext-enable xdebug \
 && curl -fsSL -o /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
 && chmod +x /usr/local/bin/wp \
 && apt-get update && apt-get install -y --no-install-recommends less default-mysql-client \
 && rm -rf /var/lib/apt/lists/*

COPY php.ini /usr/local/etc/php/conf.d/zz-dev.ini
COPY xdebug.ini /usr/local/etc/php/conf.d/zz-xdebug.ini
