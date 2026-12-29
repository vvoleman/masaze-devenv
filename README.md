# Anna Lou – vývojové prostředí

Docker prostředí pro vývoj šablony [masaze-theme](https://github.com/vvoleman/masaze-theme), pluginu údajů salonu [masaze-core](https://github.com/vvoleman/masaze-core) a pluginu poukazů `vvoleman-vouchers` (repo [masaze-vouchers](https://github.com/vvoleman/masaze-vouchers)). WordPress core je jen ve volume, do gitu jde jen náš kód.

| Služba | Adresa |
|---|---|
| Web | http://localhost:8080 |
| Administrace | http://localhost:8080/wp-admin |
| Mailpit (zachycené e-maily) | http://localhost:8025 |
| MariaDB 10.11 | `127.0.0.1:3307` |

Všechny porty jsou navázané jen na `127.0.0.1`.

## Požadavky (Windows + WSL)

- WSL 2 a Docker (Docker Desktop s WSL integrací, nebo Docker Engine přímo ve WSL).
- `git` a `make` ve WSL (`sudo apt install make git`).
- Repo měj ve WSL, např. `~/projects/masaze-devenv`. Na `/mnt/c/...` je Docker výrazně pomalejší.
- Pro `make e2e` Node 22 ve WSL. Ostatní nástroje (PHP, Composer, Node pro build) běží v kontejneru `tools`.

## První spuštění

```bash
git clone git@github.com:vvoleman/masaze-devenv.git && cd masaze-devenv
make init      # .env, naklonuje šablonu a pluginy do ./src, build, start, seed
```

`make init` vytvoří `.env` z `.env.example`. Hesla v něm si změň (jde jen o lokální prostředí, ale necommituje se).

## Každodenní příkazy

```
make up          spustí prostředí
make stop        zastaví (data zůstanou)
make seed        doplní/obnoví testovací data (idempotentní)
make seed SEED_REFILL=1   přepíše obsah úvodní stránky, Masáží, Ceníku a Kurzů z patternů šablony
make reset       smaže WP i databázi a postaví vše znovu
make wp a="…"    WP-CLI, např. make wp a="plugin list"
make shell       shell ve WP kontejneru
make logs        sleduje wp-content/debug.log
make build       build bloků šablony a pluginu masaze-core (npm run build)
make check       PHPCS + PHPStan + PHPUnit + audit závislostí
make e2e         Playwright testy proti běžícímu webu
make zip         release ZIPy šablony a pluginů do ./dist
```

GitHub Actions se záměrně nepoužívají (free tier). Kontroly běží lokálně přes `make check` a `make e2e`.

## Co dělá `make seed`

- Nainstaluje WordPress v češtině, časové pásmo Praha, hezké odkazy.
- WooCommerce: CZ, CZK bez desetin, HPOS, jen **bankovní převod** s testovacím účtem.
- Masáže jako variabilní virtuální produkty v kategorii **Masáže** (varianta = délka, ceny podle ceníku z návrhu). Jsou jediným zdrojem názvů, popisků a cen: čte je úvodní stránka, stránka Masáže i Ceník. Doporučené produkty (hvězdička) se ukazují na úvodní stránce. Prodávají se jako poukazy, Kraniosakrální terapie jako permanentka na 5 vstupů; ručně upravené produkty seed nemění.
- Stránky (Úvod z patternu homepage, Masáže, Ceník, Kurzy, Kontakt, Novinky, právní stránky), hlavní menu, logo, ukázkové novinky; aktivuje šablonu `vvoleman-masaze` a pluginy `vvoleman-core` a `vvoleman-vouchers`.
- Odstoupení od smlouvy: plugin `eu-order-withdrawal-button-for-woocommerce` a stránka `/odstoupeni-od-smlouvy/` s formulářem, na kterou vede odkaz z patičky. Nastaví se jen při první instalaci pluginu, pozdější úpravy seed nepřepisuje.
- Všechny e-maily jdou do Mailpitu (mu-plugin `docker/mu-plugins/dev-mailpit.php`, aktivní jen při `WP_ENVIRONMENT_TYPE=local`).

## Úlohy na pozadí

Vystavení a odeslání poukazů běží na pozadí (Action Scheduler). Spouští je služba `cron` (`scripts/cron.sh`) každou minutu, takže po přepnutí objednávky na „Zpracovává se“ poukaz přijde nejpozději asi za dvě minuty. Hned je pustíš přes `make wp a="action-scheduler run"`, výpis služby ukáže `docker compose logs cron`.

## Xdebug v PhpStormu

1. `make xdebug-on` (vypnutí `make xdebug-off`; vypnutý Xdebug nezpomaluje).
2. PhpStorm → *Settings → PHP → Servers*: přidej server **`masaze`**, host `localhost`, port `8080`, debugger Xdebug, zapni *Use path mappings*:
   - `src/masaze-theme` → `/var/www/html/wp-content/themes/vvoleman-masaze`
   - `src/masaze-vouchers` → `/var/www/html/wp-content/plugins/vvoleman-vouchers`
   - `src/masaze-core` → `/var/www/html/wp-content/plugins/vvoleman-core`
3. Zapni naslouchání (telefonek) a v prohlížeči použij rozšíření *Xdebug helper* (IDE key `PHPSTORM`) nebo přidej `?XDEBUG_TRIGGER=1`.
4. Port 9003. Pokud spojení nepřichází, povol ho ve Windows firewallu pro WSL.

Pro našeptávání WordPress/WooCommerce funkcí slouží stuby ve `vendor/` šablony a pluginu (`php-stubs/*`), které nainstaluje `make install`.

## Struktura

```
compose.yaml            WordPress (PHP 8.4, Xdebug, WP-CLI), MariaDB, Mailpit, tools
docker/wordpress/       Dockerfile, php.ini, xdebug.ini
docker/tools/           PHP CLI + Composer + Node pro build a kontroly
docker/mu-plugins/      jen pro vývoj (Mailpit)
scripts/seed.sh         příprava webu přes WP-CLI
scripts/cron.sh         úlohy na pozadí každou minutu (služba cron)
tests/e2e/              Playwright (smoke test, později celý nákup poukazu)
src/                    naklonovaná repa šablony a pluginů (každé je samostatný git repozitář)
```

## Repozitáře v `src/` a PhpStorm

`src/masaze-theme`, `src/masaze-core` a `src/masaze-vouchers` jsou samostatné git repozitáře uvnitř devenv. Nejsou v `.gitignore`, aby je PhpStorm indexoval. Ve *Settings → Version Control → Directory Mappings* je PhpStorm obvykle najde sám (jinak je přidej jako Git kořeny), commit a push pak dělá zvlášť do každého repa.

V devenv **nepoužívej `git add -A` ani `git add .`**: přidal by vnořená repa jako gitlinky. Commituj konkrétní soubory (`git add Makefile scripts/seed.sh …`). Kdyby se gitlink přesto přidal, odeber ho `git rm --cached src/<repo>`.

## Verze PHP

`PHP_VERSION` v `.env` (výchozí 8.4). Active24 podporuje 8.2–8.5. Kód cílí na PHP 8.2+ (`Requires PHP: 8.2`), ale PHP 8.2 končí bezpečnostní podpora 31. 12. 2026, takže na produkci doporučuji 8.4.
