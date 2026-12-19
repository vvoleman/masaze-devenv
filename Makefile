SHELL := /bin/bash
-include .env
export

DC    := docker compose
WPX   := $(DC) exec -T -u www-data -e HOME=/tmp wordpress
TOOLS := $(DC) run --rm --user $$(id -u):$$(id -g) tools

THEME_REPO  ?= git@github.com:vvoleman/masaze-theme.git
PLUGIN_REPO ?= git@github.com:vvoleman/masaze-vouchers.git
CORE_REPO   ?= git@github.com:vvoleman/masaze-core.git

.PHONY: help init clone up down stop reset seed wp shell logs xdebug-on xdebug-off \
        install build lint analyse test audit check e2e zip

help: ## Přehled příkazů
	@grep -hE '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

init: ## První spuštění: .env, klon rep, build, start, seed
	@[ -f .env ] || { cp .env.example .env; echo "Vytvořen .env, změň hesla."; }
	$(MAKE) clone up install build seed

clone: ## Naklonuje šablonu a pluginy do ./src (pokud tam nejsou)
	@[ -d src/masaze-theme/.git ]    || git clone $(THEME_REPO) src/masaze-theme
	@[ -d src/masaze-vouchers/.git ] || git clone $(PLUGIN_REPO) src/masaze-vouchers
	@[ -d src/masaze-core/.git ]     || git clone $(CORE_REPO) src/masaze-core

up: ## Spustí prostředí
	$(DC) up -d --build --wait
	@echo "Web: $(WP_URL)  |  Admin: $(WP_URL)/wp-admin  |  E-maily: http://localhost:$(MAILPIT_PORT)"

stop: ## Zastaví kontejnery (data zůstanou)
	$(DC) stop

down: ## Odstraní kontejnery (data zůstanou)
	$(DC) down

reset: ## Smaže WordPress i databázi (volumes) a postaví vše znovu
	$(DC) down --volumes
	$(MAKE) up seed

seed: ## Nainstaluje WP, Woo, češtinu, platbu převodem, poukazy a stránky
	@# Po `up` kontejner ještě chvíli kopíruje WordPress do prázdného volume; počká se nejvýš 120 s.
	@$(DC) exec -T wordpress bash -c 'for i in $$(seq 1 60); do [ -f /var/www/html/wp-includes/version.php ] && [ -f /var/www/html/wp-config.php ] && exit 0; sleep 2; done; echo "WordPress se do 120 s nenakopíroval." >&2; exit 1'
	$(DC) exec -T -u root wordpress chown www-data:www-data /var/www/html/wp-content /var/www/html/wp-content/plugins /var/www/html/wp-content/themes
	$(DC) exec -T -u www-data -e HOME=/tmp -e WP_URL=$(WP_URL) -e WP_ADMIN_USER=$(WP_ADMIN_USER) \
		-e WP_ADMIN_PASSWORD=$(WP_ADMIN_PASSWORD) -e WP_ADMIN_EMAIL=$(WP_ADMIN_EMAIL) -e MAILPIT_PORT=$(MAILPIT_PORT) -e SEED_REFILL=$(SEED_REFILL) \
		wordpress bash /scripts/seed.sh

wp: ## WP-CLI, např. make wp a="plugin list"
	$(WPX) wp $(a)

shell: ## Shell ve WordPress kontejneru
	$(DC) exec -u www-data wordpress bash

logs: ## debug.log WordPressu
	$(DC) exec wordpress tail -n 50 -f /var/www/html/wp-content/debug.log

xdebug-on: ## Zapne Xdebug a restartuje WP
	sed -i 's/^XDEBUG_MODE=.*/XDEBUG_MODE=debug/' .env && $(DC) up -d wordpress

xdebug-off: ## Vypne Xdebug
	sed -i 's/^XDEBUG_MODE=.*/XDEBUG_MODE=off/' .env && $(DC) up -d wordpress

i18n: ## Překlady pluginů (poukazy, core): .pot ze zdrojů, z cs_CZ.po pak .mo a JSON pro skripty (.po se upravuje ručně)
	$(call i18n_plugin,vvoleman-vouchers,src/masaze-vouchers)
	$(call i18n_plugin,vvoleman-core,src/masaze-core)

# $(1) = slug a text domain pluginu, $(2) = složka repa.
define i18n_plugin
	$(DC) exec -T -u www-data wordpress bash -c 'set -e; rm -rf /tmp/l10n; cp -r wp-content/plugins/$(1)/languages /tmp/l10n; cd wp-content/plugins/$(1); \
	  wp i18n make-pot . /tmp/l10n/$(1).pot --slug=$(1) --domain=$(1) --exclude=vendor,tests,dist,bin,node_modules; \
	  cd /tmp/l10n; [ -f $(1)-cs_CZ.po ] || cp $(1).pot $(1)-cs_CZ.po; \
	  wp i18n update-po $(1).pot $(1)-cs_CZ.po; rm -f *.json *.mo; wp i18n make-mo $(1)-cs_CZ.po .; \
	  cp $(1)-cs_CZ.po /tmp/po.bak; wp i18n make-json $(1)-cs_CZ.po .; mv /tmp/po.bak $(1)-cs_CZ.po'
	rm -f $(2)/languages/*.json $(2)/languages/*.mo
	$(DC) cp wordpress:/tmp/l10n/. $(2)/languages/
endef

install: ## composer install + npm ci v šabloně a pluginech
	$(TOOLS) bash -c 'set -e; cd theme && composer install && npm ci; cd ../plugin && composer install; cd ../core && composer install && npm ci'

build: ## Build bloků šablony a pluginu údajů salonu
	$(TOOLS) bash -c 'set -e; cd theme && npm run build; cd ../core && npm run build'

lint: ## PHPCS (WordPress + bezpečnostní pravidla)
	$(TOOLS) bash -c 'set -e; cd theme && composer lint; cd ../plugin && composer lint; cd ../core && composer lint'

analyse: ## PHPStan
	$(TOOLS) bash -c 'set -e; cd theme && composer analyse; cd ../plugin && composer analyse; cd ../core && composer analyse'

test: ## PHPUnit (pluginy)
	$(TOOLS) bash -c 'set -e; cd plugin && composer test; cd ../core && composer test'

audit: ## Zranitelné závislosti (composer audit, npm audit)
	$(TOOLS) bash -c 'set -e; cd theme && composer audit && npm audit --omit=dev; cd ../plugin && composer audit; cd ../core && composer audit && npm audit --omit=dev'

check: lint analyse test audit ## Vše výše najednou (místo GitHub Actions)

e2e: ## Playwright testy proti běžícímu webu
	cd tests/e2e && npm ci && npx playwright install chromium && WP_URL=$(WP_URL) WP_ADMIN_USER=$(WP_ADMIN_USER) WP_ADMIN_PASSWORD=$(WP_ADMIN_PASSWORD) MAILPIT_URL=http://localhost:$(MAILPIT_PORT) npx playwright test

zip: ## Release ZIPy šablony a pluginů do ./dist
	mkdir -p dist
	$(TOOLS) bash -c 'set -e; cd theme && composer release; cd ../plugin && composer release; cd ../core && composer release'
	cp src/masaze-theme/dist/*.zip src/masaze-vouchers/dist/*.zip src/masaze-core/dist/*.zip dist/
