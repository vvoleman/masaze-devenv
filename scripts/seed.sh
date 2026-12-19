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
wp plugin activate annalou-core annalou-vouchers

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

# Základní stránky (slug => název).
page_id() { wp post list --post_type=page --name="$1" --field=ID --post_status=any | head -n1; }
ensure_page() {
  local slug="$1" title="$2" id
  id=$(page_id "$slug")
  [ -n "$id" ] || id=$(wp post create --post_type=page --post_status=publish --post_name="$slug" --post_title="$title" --porcelain)
  echo "$id"
}
# Stránky z prvního seedu měly české slugy z názvu; přejmenuj je, ať sedí s odkazy.
for pair in "masaze=Masáže" "cenik=Ceník" "kurzy=Kurzy" "kontakt=Kontakt" "novinky=Novinky"; do
  slug="${pair%%=*}"; title="${pair#*=}"
  old=$(wp post list --post_type=page --title="$title" --field=ID | head -n1)
  [ -n "$old" ] && [ -z "$(page_id "$slug")" ] && wp post update "$old" --post_name="$slug" >/dev/null
done
front=$(ensure_page uvod "Úvod")
masaze=$(ensure_page masaze "Masáže")
cenik=$(ensure_page cenik "Ceník")
ensure_page masaz-az-k-vam "Masáž až k vám" >/dev/null
kurzy=$(ensure_page kurzy "Kurzy masáže")
kontakt=$(ensure_page kontakt "Kontakt")
novinky=$(ensure_page novinky "Novinky")
for pair in "permanentky=Permanentky" "obchodni-podminky=Obchodní podmínky" "platba-a-doruceni=Platba a doručení poukazu" "ochrana-osobnich-udaju=Ochrana osobních údajů"; do
  ensure_page "${pair%%=*}" "${pair#*=}" >/dev/null
done
wp post update "$kontakt" --page_template=page-contact --post_excerpt="Najdete nás přímo na Mírovém náměstí, v 1. patře nad McDonald's." >/dev/null
wp post update "$kurzy" --post_title="Kurzy masáže" --post_excerpt="Rekvalifikační kurz s akreditací MŠMT: Masér pro sportovní a rekondiční masáže." >/dev/null
wp option update show_on_front page
wp option update page_on_front "$front"
wp option update page_for_posts "$novinky"
wp option update wp_page_for_privacy_policy "$(page_id ochrana-osobnich-udaju)"

# Obchod = Dárkové poukazy.
shop=$(wp option get woocommerce_shop_page_id)
[ -n "$shop" ] && wp eval "wp_update_post( array( 'ID' => (int) $shop, 'post_title' => 'Dárkové poukazy', 'post_name' => 'darkove-poukazy', 'page_template' => 'default' ), true );"

# Logo a dočasná ukázková fotka (vodoznak, jen pro vývoj).
theme_dir=/var/www/html/wp-content/themes/annalou
if [ -z "$(wp theme mod get custom_logo --field=value 2>/dev/null)" ]; then
  logo=$(wp media import "$theme_dir/assets/images/logo.png" --title="Anna Lou logo" --porcelain)
  wp theme mod set custom_logo "$logo"
fi
photo=$(wp post list --post_type=attachment --title="Salon (ukázka)" --field=ID | head -n1)
[ -n "$photo" ] || photo=$(wp media import "$theme_dir/docs/design/html/assets/salon.jpg" --title="Salon (ukázka)" --alt="Masérky Anna Lou při masáži" --porcelain)

# Ukázkové novinky (pro sekci Nejnovější příspěvky).
post() {
  [ -n "$(wp post list --post_type=post --title="$1" --field=ID)" ] && return
  wp post create --post_type=post --post_status=publish --post_title="$1" --post_date="$2" --post_excerpt="$3" \
    --post_content="<!-- wp:paragraph --><p>$3</p><!-- /wp:paragraph -->" >/dev/null
}
# Výchozí příspěvek WordPressu do koše (ať v novinkách nestraší).
for t in "Hello world!" "Ahoj všichni!"; do
  for id in $(wp post list --post_type=post --title="$t" --field=ID); do wp post delete "$id" >/dev/null; done
done
post "Kraniosakrální terapie" "2026-03-06 10:00:00" "Tato terapie je nyní dostupná i u nás. Je jemná a přesto velmi účinná."
post "Vánoční poukazy" "2026-11-20 10:00:00" "Poukaz pod stromeček stihnete objednat do 22. prosince. Přijde e-mailem jako PDF."
post "Nová masérka v týmu" "2026-12-01 10:00:00" "Od prosince u nás masíruje nová kolegyně, specialistka na olejovou masáž."

# Obsah stránek z patternů šablony (jen prázdné stránky). Hero dostane ukázkovou fotku.
fill_from_pattern() {
  [ -n "$(wp post get "$1" --field=post_content)" ] && return
  PAGE="$1" PATTERN="$2" PHOTO="$photo" wp eval '
    $pattern = WP_Block_Patterns_Registry::get_instance()->get_registered( getenv( "PATTERN" ) );
    if ( ! $pattern ) { WP_CLI::error( "Pattern " . getenv( "PATTERN" ) . " chybí." ); }
    $photo   = (int) getenv( "PHOTO" );
    $content = str_replace(
      "<!-- wp:annalou/hero {\"align\":\"full\"} -->",
      "<!-- wp:annalou/hero " . wp_json_encode( array( "align" => "full", "mediaId" => $photo, "mediaUrl" => (string) wp_get_attachment_url( $photo ) ) ) . " -->",
      $pattern["content"]
    );
    wp_update_post( array( "ID" => (int) getenv( "PAGE" ), "post_content" => $content ), true );
  '
}
fill_from_pattern "$front" annalou/page-home
fill_from_pattern "$masaze" annalou/services-list
fill_from_pattern "$cenik" annalou/pricelist
fill_from_pattern "$kurzy" annalou/page-courses
wp post update "$masaze" --post_title="Naše masáže" --page_template=page-wide --post_excerpt="Poprvé na masáži? Přijďte osprchovaní a s dobrou náladou, o zbytek se postaráme." >/dev/null
wp post update "$cenik" --post_title="Ceník masáží" --page_template=page-wide --post_excerpt="Platný od října 2023. Ceny jsou v Kč za jednu masáž." >/dev/null

# Hlavní menu (wp_navigation, blok Navigace ho najde jako výchozí).
if [ -z "$(wp post list --post_type=wp_navigation --title='Hlavní menu' --field=ID)" ]; then
  link() { printf '<!-- wp:navigation-link {"label":"%s","type":"page","id":%s,"url":"%s","kind":"post-type"} /-->' "$1" "$2" "$(wp post url "$2")"; }
  nav="$(link 'Masáže' "$masaze")$(link 'Ceník' "$cenik")$(link 'Dárkové poukazy' "$shop")$(link 'Masáž až k vám' "$(page_id masaz-az-k-vam)")$(link 'Kurzy' "$kurzy")$(link 'Kontakt' "$kontakt")"
  wp post create --post_type=wp_navigation --post_status=publish --post_title="Hlavní menu" --post_content="$nav" >/dev/null
fi

# Patička e-mailů WooCommerce: údaje salonu přes zástupné symboly šablony.
wp option update woocommerce_email_footer_text 'Anna Lou · {annalou_address} · {annalou_phone} · {annalou_email}'

wp cache flush
echo "Hotovo: $WP_URL (admin: $WP_ADMIN_USER), e-maily: http://localhost:${MAILPIT_PORT:-8025}"
