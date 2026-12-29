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
wp theme activate vvoleman-masaze
wp plugin activate vvoleman-core vvoleman-vouchers

# Údaje salonu (Nastavení → Údaje provozovny); plugin vvoleman-core sám žádné nemá. Jen když ještě nejsou uložené.
if [ -z "$(wp option list --search=vvoleman_core_site_info --field=option_name)" ]; then
  wp option update vvoleman_core_site_info --format=json <<'JSON'
{
  "name": "Anna Lou – thajské relaxační masáže",
  "phone": "725 281 398",
  "phone_note": "Objednávky telefonem ideálně ráno 8–9 h.",
  "email": "info@masazeusti.cz",
  "street": "Mírové náměstí 33",
  "postcode": "400 01",
  "city": "Ústí nad Labem",
  "address_note": "1. patro nad McDonald's, zvonek „Anna Lou“",
  "hours": [
    { "days": "Pondělí–pátek", "time": "9:00–19:00" },
    { "days": "Sobota–neděle", "time": "víkendová masáž po domluvě" }
  ],
  "hours_short": "po–pá 9–19",
  "booking_note": "Objednávejte se ideálně týden předem",
  "booking_url": "https://rezervace.masazeusti.cz/",
  "facebook_url": "https://www.facebook.com/masazeusti"
}
JSON
fi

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
  '{"enabled":"yes","title":"Bankovní převod","description":"Po odeslání objednávky uvidíte číslo účtu a variabilní symbol. Stejné údaje vám pošleme e-mailem. Poukaz odešleme po připsání platby.","instructions":"","account_details":""}'
wp option update woocommerce_bacs_accounts --format=json \
  '[{"account_name":"Anna Lou (TEST)","account_number":"123456789","bank_name":"Testovací banka","sort_code":"0100","iban":"CZ6501000000000123456789","bic":"KOMBCZPP"}]'

# Masáže = produkty WooCommerce v kategorii Masáže (jediný zdroj názvů, popisků a cen).
# Variabilní produkt, varianta = délka. Pořadí podle menu_order, „doporučené“ jsou na úvodní stránce.
cat_id=$(wp wc product_cat list --user=1 --slug=masaze --field=id 2>/dev/null | head -n1)
[ -n "$cat_id" ] || cat_id=$(wp wc product_cat create --user=1 --name="Masáže" --slug=masaze --porcelain)
order=0
service() {
  local name="$1" desc="$2" featured="$3"; shift 3
  local id options="" pair
  order=$((order + 1))
  id=$(wp post list --post_type=product --title="$name" --field=ID --format=ids)
  if [ -n "$id" ]; then
    # Produkty ze starších seedů (bez kategorie Masáže) se nahradí; ostatní nechej, jak jsou.
    wp post term list "$id" product_cat --field=slug | grep -qx masaze && { echo "= $name"; return; }
    wp post delete "$id" >/dev/null
  fi
  for pair in "$@"; do options="$options,\"${pair%%=*}\""; done
  id=$(wp wc product create --user=1 --name="$name" --type=variable --virtual=true --featured="$featured" \
       --short_description="$desc" --menu_order="$order" --categories="[{\"id\":$cat_id}]" \
       --attributes="[{\"name\":\"Délka\",\"variation\":true,\"visible\":true,\"options\":[${options#,}]}]" \
       --porcelain)
  for pair in "$@"; do
    wp wc product_variation create "$id" --user=1 --regular_price="${pair##*=}" --virtual=true \
      --attributes="[{\"name\":\"Délka\",\"option\":\"${pair%%=*}\"}]" >/dev/null
  done
  echo "+ $name"
}
# Ukázkové produkty z prvního seedu, které v ceníku nejsou.
for t in "Thajská masáž" "Aromaterapeutická masáž"; do
  for id in $(wp post list --post_type=product --title="$t" --field=ID); do wp post delete "$id" >/dev/null; done
done
service "Tradiční thajská masáž" "Suchá masáž bez oleje, v pohodlném oblečení, které vám půjčíme. Tlak, protažení a uvolnění celého těla podle 2500 let staré tradice." true "60 min=1000" "90 min=1500"
service "Thajská olejová masáž" "Thajská technika spojená s masáží celého těla teplým olejem. Uvolní napětí i ztuhlé svaly. U nás nejoblíbenější." true "60 min=1000" "90 min=1500"
service "Reflexní masáž nohou" "Tlak na reflexní body chodidel a lýtek. Uleví po dni na nohou a uvolní celé tělo." true "30 min=600" "60 min=1000"
service "Indická masáž hlavy" "Antistresová masáž hlavy, šíje a ramen. Často ji vyhledávají lidé s migrénou." true "30 min=600" "60 min=1000"
service "Masáž zad a šíje" "Intenzivní, ale šetrná masáž krku, šíje, ramen a paží. Pomáhá při bolestech hlavy a ztuhlých zádech." true "30 min=600" "60 min=1000"
service "Sportovní masáž" "Hloubková masáž namožených svalů před výkonem i po něm. Urychlí regeneraci." false "60 min=1000" "90 min=1500"
service "Havajská masáž" "Plynulé tahy předloktím po celém těle s teplým olejem. Hluboce uvolňuje a zklidní mysl." false "60 min=1000" "90 min=1500"
service "Manuální lymfodrenáž" "Jemné rytmické tahy podporují odtok lymfy a pomáhají při otocích." true "60 min=1000" "90 min=1500"
service "Masáž těhotných" "Šetrná masáž vleže na boku na polštářích, aby bylo těhotenství o něco příjemnější." true "60 min=1000" "90 min=1500"
service "Masáž lávovými kameny" "Nahřáté lávové kameny a olej prohřejí a uvolní svaly do hloubky." true "60 min=1500" "90 min=1800"
service "Baňkování" "Podtlakové baňky uvolní ztuhlé svaly zad a prokrví tkáně." false "30 min=1000"
service "Medová masáž zad" "Detoxikační masáž zad medem, který vytahuje toxiny a prohřívá." false "30 min=1000"
service "Kraniosakrální terapie" "Velmi jemná terapie hlavy a páteře. Pomáhá při stresu, nespavosti a bolestech hlavy." false "30 min=1500"
# Masáže se prodávají jako poukazy, kraniosakrální terapie jako permanentka na 5 vstupů (záložka Poukaz u produktu).
# Uložení produktu v administraci typ vždy zapíše (i „není poukaz“), takže chybí jen u ručně neupravených.
for id in $(wp post list --post_type=product --product_cat=masaze --field=ID --format=ids); do
  wp post meta get "$id" _vvoleman_vouchers_type >/dev/null 2>&1 && continue
  if [ "$(wp post get "$id" --field=post_title)" = "Kraniosakrální terapie" ]; then
    wp post meta update "$id" _vvoleman_vouchers_entries 5 >/dev/null
    wp post meta update "$id" _vvoleman_vouchers_type pass >/dev/null
  else
    wp post meta update "$id" _vvoleman_vouchers_type voucher >/dev/null
  fi
done
# Časté dotazy kategorie Masáže (detail produktu; v administraci Produkty → Kategorie). Jen když ještě nejsou.
# {validity} nahradí plugin vvoleman-core platností poukazu z nastavení vvoleman-vouchers.
if [ -z "$(wp term meta get "$cat_id" vvoleman_core_faq 2>/dev/null)" ]; then
  CAT="$cat_id" wp eval '
    $faq = array(
      array( "question" => "Jak a kdy poukaz dostanu?", "answer" => "Po objednávce vám pošleme platební údaje a QR kód. Jakmile platba dorazí na účet, pošleme poukaz jako PDF e-mailem, obvykle do 1 pracovního dne." ),
      array( "question" => "Jak dlouho poukaz platí?", "answer" => "{validity} od zaplacení. Po vypršení lze platnost prodloužit za 100 Kč." ),
      array( "question" => "Jak si obdarovaný objedná termín?", "answer" => "Online přes rezervační systém, nebo telefonicky na {phone}. Při rezervaci uvede kód poukazu. Objednejte se ideálně 7 dní předem a nejpozději 14 dní před koncem platnosti." ),
      array( "question" => "Můžu termín zrušit nebo přesunout?", "answer" => "Ano, nejpozději 1 den před masáží. V den masáže už to nejde a poukaz propadá." ),
      array( "question" => "Musí se poukaz tisknout?", "answer" => "Ano, vytištěný poukaz se odevzdává při masáži. Nelze ho vyměnit za hotovost." ),
    );
    ( new Vvoleman\Core\Faq\FaqRepository() )->save_term( (int) getenv( "CAT" ), Vvoleman\Core\Domain\Faq\FaqList::from_mixed( $faq ) );
  '
fi

# Štítek „Nejoblíbenější“ v obchodě = značka produktu nejoblibenejsi (v administraci Produkty → Štítky).
wp term get product_tag nejoblibenejsi --by=slug >/dev/null 2>&1 || wp term create product_tag "Nejoblíbenější" --slug=nejoblibenejsi >/dev/null
wp post term set "$(wp post list --post_type=product --title="Thajská olejová masáž" --field=ID | head -n1)" product_tag nejoblibenejsi --by=slug >/dev/null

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

# Odstoupení od smlouvy (plugin vendidero, česky ho překládá vvoleman-vouchers). Jen při první instalaci,
# pozdější úpravy stránky a nastavení seed nepřepisuje.
withdrawal=eu-order-withdrawal-button-for-woocommerce
if ! wp plugin is-installed "$withdrawal"; then
  # Volby předem: `option add` existující hodnotu nezmění a plugin pak svou výchozí nepoužije.
  wp option add eu_owb_woocommerce_guest_order_validation none || true
  wp option add eu_owb_woocommerce_enable_embed no || true # odkaz je v patičce šablony
  wp plugin install "$withdrawal" --activate
  # Stránku s formulářem plugin založí sám, ale jen jako koncept.
  wp post update "$(wp option get woocommerce_withdraw_from_contract_page_id)" --post_status=publish \
    --post_name=odstoupeni-od-smlouvy --post_title="Odstoupení od smlouvy"
else
  wp plugin activate "$withdrawal"
fi

# Obchod = Dárkové poukazy.
shop=$(wp option get woocommerce_shop_page_id)
[ -n "$shop" ] && wp eval "wp_update_post( array( 'ID' => (int) $shop, 'post_title' => 'Dárkové poukazy', 'post_name' => 'darkove-poukazy', 'page_template' => 'default' ), true );"

# Logo a dočasná ukázková fotka (vodoznak, jen pro vývoj).
theme_dir=/var/www/html/wp-content/themes/vvoleman-masaze
if [ -z "$(wp theme mod get custom_logo --field=value 2>/dev/null)" ]; then
  logo=$(wp media import "$theme_dir/assets/images/logo.png" --title="Anna Lou logo" --porcelain)
  wp theme mod set custom_logo "$logo"
fi
photo=$(wp post list --post_type=attachment --title="Salon (ukázka)" --field=ID | head -n1)
[ -n "$photo" ] || photo=$(wp media import "$theme_dir/docs/design/html/assets/salon.jpg" --title="Salon (ukázka)" --alt="Masérky Anna Lou při masáži" --porcelain)

# Masáže bez vlastní fotky dostanou ukázkovou fotku (obrázek produktu na detailu i v obchodě).
for id in $(wp post list --post_type=product --product_cat=masaze --field=ID --format=ids); do
  [ -n "$(wp post meta get "$id" _thumbnail_id 2>/dev/null)" ] || wp post meta update "$id" _thumbnail_id "$photo" >/dev/null
done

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

# Obsah stránek z patternů šablony (jen prázdné stránky nebo s výchozím obsahem WooCommerce bez prvků šablony;
# SEED_REFILL=1 přepíše i vyplněné).
# Hero dostane ukázkovou fotku.
fill_from_pattern() {
  local current
  current=$(wp post get "$1" --field=post_content)
  [ "${SEED_REFILL:-0}" != 1 ] && [ -n "$current" ] && { [ "${3:-}" != woo ] || grep -q vt- <<<"$current"; } && return
  PAGE="$1" PATTERN="$2" PHOTO="$photo" wp eval '
    $pattern = WP_Block_Patterns_Registry::get_instance()->get_registered( getenv( "PATTERN" ) );
    if ( ! $pattern ) { WP_CLI::error( "Pattern " . getenv( "PATTERN" ) . " chybí." ); }
    $photo   = (int) getenv( "PHOTO" );
    $content = str_replace(
      "<!-- wp:vvoleman-theme/hero {\"align\":\"full\"} -->",
      "<!-- wp:vvoleman-theme/hero " . wp_json_encode( array( "align" => "full", "mediaId" => $photo, "mediaUrl" => (string) wp_get_attachment_url( $photo ) ) ) . " -->",
      $pattern["content"]
    );
    // Prázdné fotky (obrázek s třídou vt-photo) dostanou ukázkovou fotku, jinak by se na webu nezobrazily.
    $content = preg_replace_callback(
      "#<!-- wp:image (\{[^{}]*\"className\":\"vt-photo\"[^{}]*\}) -->\s*<figure class=\"([^\"]*)\"><img alt=\"\"( style=\"[^\"]*\")?/>#",
      static function ( array $m ) use ( $photo ): string {
        $attrs = array( "id" => $photo ) + (array) json_decode( $m[1], true );
        $img   = sprintf( "<img src=\"%s\" alt=\"\" class=\"wp-image-%d\"%s/>", esc_url( (string) wp_get_attachment_image_url( $photo, "large" ) ), $photo, $m[3] ?? "" );
        return "<!-- wp:image " . wp_json_encode( $attrs, JSON_UNESCAPED_SLASHES ) . " -->\n<figure class=\"" . $m[2] . "\">" . $img;
      },
      $content
    );
    // wp_update_post čeká oslashovaná data; bez wp_slash by zmizela zpětná lomítka z \u002d v atributech bloků.
    wp_update_post( wp_slash( array( "ID" => (int) getenv( "PAGE" ), "post_content" => $content ) ), true );
  '
}
fill_from_pattern "$front" vvoleman-theme/page-home
fill_from_pattern "$masaze" vvoleman-theme/services-list
fill_from_pattern "$cenik" vvoleman-theme/pricelist
fill_from_pattern "$kurzy" vvoleman-theme/page-courses
fill_from_pattern "$kontakt" vvoleman-theme/contact-media
cart=$(wp option get woocommerce_cart_page_id)
fill_from_pattern "$cart" vvoleman-theme/page-cart woo
wp post update "$cart" --post_title="Váš košík" --post_name=kosik >/dev/null
checkout=$(wp option get woocommerce_checkout_page_id)
fill_from_pattern "$checkout" vvoleman-theme/page-checkout woo
wp post update "$checkout" --post_title="Pokladna" --post_name=pokladna >/dev/null
wp post update "$masaze" --post_title="Naše masáže" --page_template=page-wide --post_excerpt="Poprvé na masáži? Přijďte osprchovaní a s dobrou náladou, o zbytek se postaráme." >/dev/null
wp post update "$cenik" --post_title="Ceník masáží" --page_template=page-wide --post_excerpt="Platný od října 2023. Ceny jsou v Kč za jednu masáž." >/dev/null

# Hlavní menu (wp_navigation, blok Navigace ho najde jako výchozí).
if [ -z "$(wp post list --post_type=wp_navigation --title='Hlavní menu' --field=ID)" ]; then
  link() { printf '<!-- wp:navigation-link {"label":"%s","type":"page","id":%s,"url":"%s","kind":"post-type"} /-->' "$1" "$2" "$(wp post url "$2")"; }
  nav="$(link 'Masáže' "$masaze")$(link 'Ceník' "$cenik")$(link 'Dárkové poukazy' "$shop")$(link 'Masáž až k vám' "$(page_id masaz-az-k-vam)")$(link 'Kurzy' "$kurzy")$(link 'Kontakt' "$kontakt")"
  wp post create --post_type=wp_navigation --post_status=publish --post_title="Hlavní menu" --post_content="$nav" >/dev/null
fi

# Patička e-mailů WooCommerce: údaje salonu přes zástupné symboly šablony.
wp option update woocommerce_email_footer_text $'Anna Lou\n{vvoleman_core_address}\n{vvoleman_core_phone}\n{vvoleman_core_email}'

wp cache flush
echo "Hotovo: $WP_URL (admin: $WP_ADMIN_USER), e-maily: http://localhost:${MAILPIT_PORT:-8025}"
