#!/usr/bin/env bash
# Připraví lokální web od nuly. Spouští se uvnitř kontejneru wordpress (make seed).
set -euo pipefail
wp() { command wp --allow-root "$@"; }

if ! wp core is-installed 2>/dev/null; then
  wp core install --url="$WP_URL" --title="Anna Lou – thajské masáže (DEV)" \
    --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASSWORD" \
    --admin_email="$WP_ADMIN_EMAIL" --skip-email
fi

wp language core install cs_CZ --activate
wp option update timezone_string 'Europe/Prague'
wp option update date_format 'j. n. Y'
wp option update time_format 'G:i'
wp rewrite structure '/%postname%/' --hard

wp plugin install woocommerce --activate
wp language plugin install woocommerce cs_CZ || true
wp plugin delete hello akismet 2>/dev/null || true
wp theme activate annalou
wp plugin activate annalou-vouchers

# WooCommerce: Česko, CZK, jen platba převodem, bez dopravy (poukazy jsou virtuální).
wp option update woocommerce_default_country 'CZ'
wp option update woocommerce_currency 'CZK'
wp option update woocommerce_price_num_decimals '0'
wp option update woocommerce_currency_pos 'right_space'
wp option update woocommerce_price_thousand_sep ' '
wp option update woocommerce_calc_taxes 'no'
wp option update woocommerce_enable_guest_checkout 'yes'
wp option update woocommerce_custom_orders_table_enabled 'yes'
wp option update woocommerce_coming_soon 'no'
wp option update woocommerce_store_address 'Mírové náměstí 33'
wp option update woocommerce_store_city 'Ústí nad Labem'
wp option update woocommerce_store_postcode '400 01'
wp option update woocommerce_email_from_name 'Anna Lou'
wp option update woocommerce_email_from_address 'info@masazeusti.test'
for gw in cod cheque paypal; do
  wp wc payment_gateway update "$gw" --enabled=false --user=1 >/dev/null 2>&1 || true
done
# Převod: účty BACS nejdou nastavit přes REST (account_details není textové pole), proto přímo options.
wp option update woocommerce_bacs_settings --format=json \
  '{"enabled":"yes","title":"Bankovní převod","description":"Platbu pošlete převodem na náš účet. Jako variabilní symbol uveďte číslo objednávky.","instructions":"","account_details":""}'
wp option update woocommerce_bacs_accounts --format=json \
  '[{"account_name":"Anna Lou (TEST)","account_number":"123456789","bank_name":"Testovací banka","sort_code":"0100","iban":"CZ6501000000000123456789","bic":"KOMBCZPP"}]'

# Poukazy: variabilní produkty podle délky (ceny z masazeusti.cz/eshop, ilustrační).
create_voucher() {
  local name="$1"; shift
  local id
  id=$(wp post list --post_type=product --title="$name" --field=ID --format=ids)
  [ -n "$id" ] && { echo "= $name existuje"; return; }
  id=$(wp wc product create --user=1 --name="$name" --type=variable --virtual=true \
       --attributes='[{"name":"Délka","variation":true,"visible":true,"options":["60 min","90 min","120 min"]}]' \
       --porcelain)
  local len price
  for pair in "$@"; do
    len="${pair%%=*}"; price="${pair##*=}"
    wp wc product_variation create "$id" --user=1 --regular_price="$price" --virtual=true \
      --attributes="[{\"name\":\"Délka\",\"option\":\"$len\"}]" >/dev/null
  done
  echo "+ $name"
}
create_voucher "Thajská masáž" "60 min=1000" "90 min=1500" "120 min=1900"
create_voucher "Aromaterapeutická masáž" "60 min=1100" "90 min=1600"
create_voucher "Masáž lávovými kameny" "60 min=1200" "90 min=1700"
create_voucher "Masáž zad a šíje" "60 min=800"

# Základní stránky.
for title in "Masáže" "Ceník" "Kurzy" "Kontakt" "Novinky"; do
  wp post list --post_type=page --title="$title" --field=ID | grep -q . || wp post create --post_type=page --post_status=publish --post_title="$title" >/dev/null
done
front=$(wp post list --post_type=page --title="Úvod" --field=ID)
[ -z "$front" ] && front=$(wp post create --post_type=page --post_status=publish --post_title="Úvod" --porcelain)
wp option update show_on_front page
wp option update page_on_front "$front"
wp option update page_for_posts "$(wp post list --post_type=page --title='Novinky' --field=ID)"

wp cache flush
echo "Hotovo: $WP_URL (admin: $WP_ADMIN_USER), e-maily: http://localhost:${MAILPIT_PORT:-8025}"
