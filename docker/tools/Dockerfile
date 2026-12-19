ARG PHP_VERSION=8.4
FROM php:${PHP_VERSION}-cli
# Nástroje pro build a kontrolu kvality: Composer, Node, git, zip.
RUN apt-get update && apt-get install -y --no-install-recommends git unzip zip rsync curl ca-certificates gnupg libzip-dev libpng-dev \
 && docker-php-ext-install zip gd \
 && curl -fsSL https://deb.nodesource.com/setup_22.x | bash - \
 && apt-get install -y --no-install-recommends nodejs \
 && rm -rf /var/lib/apt/lists/*
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
RUN mkdir -p /tmp/composer && chmod 1777 /tmp/composer
ENV COMPOSER_HOME=/tmp/composer
WORKDIR /work
