// @ts-check
const { test, expect } = require( '@playwright/test' );

// Každá šablona se vykreslí bez chyb JS a s hlavním obsahem. Data připraví `make seed`.
const pages = [
	[ 'Masáže', '/masaze/', '.annalou-service-row' ],
	[ 'Ceník', '/cenik/', '.is-style-pricelist' ],
	[ 'Novinky', '/novinky/', '.wp-block-post-template' ],
	[ 'Kontakt', '/kontakt/', '.annalou-page-header' ],
	[ 'Obchod', '/darkove-poukazy/', '.annalou-shop__grid .wc-block-product' ],
	[ 'Detail produktu', '/product/thajska-olejova-masaz/', '.vvoleman-voucher-preview' ],
	[ 'Prázdný košík', '/kosik/', '.annalou-cart-empty' ],
	[ '404', '/tahle-stranka-neexistuje/', '.annalou-card' ],
];

for ( const [ name, path, selector ] of pages ) {
	test( `šablona: ${ name }`, async ( { page } ) => {
		const errors = [];
		page.on( 'pageerror', ( error ) => errors.push( error.message ) );
		await page.goto( path );
		await expect( page.locator( selector ).first() ).toBeVisible();
		await expect( page.locator( 'body' ) ).not.toContainText( '·' );
		expect( errors ).toEqual( [] );
	} );
}

test( 'nákup poukazu: detail → košík → pokladna → potvrzení s platbou', async ( { page } ) => {
	await page.goto( '/product/thajska-olejova-masaz/' );
	await page.locator( '.annalou-tile' ).nth( 1 ).click();
	await page.fill( '#vvoleman-recipient', 'Petra Malá' );
	await expect( page.locator( '[data-voucher=recipient]' ) ).toHaveText( 'Petra Malá' );
	await Promise.all( [ page.waitForLoadState( 'networkidle' ), page.click( '.single_add_to_cart_button' ) ] );

	await page.goto( '/kosik/' );
	await expect( page.locator( '.wc-block-components-product-details__pro-koho' ) ).toContainText( 'Petra Malá' );

	await page.goto( '/pokladna/' );
	await expect( page.locator( '.wc-block-components-address-form__postcode' ) ).toHaveCount( 0 );
	await page.fill( '#email', 'e2e@example.cz' );
	await page.fill( '#billing-first_name', 'Test' );
	await page.fill( '#billing-last_name', 'Nákup' );
	await page.check( '.wc-block-checkout__terms input[type=checkbox]' );
	await Promise.all( [ page.waitForURL( /order-received/, { timeout: 30_000 } ), page.click( '.wc-block-components-checkout-place-order-button' ) ] );

	const payment = page.locator( '.vvoleman-order-payment' );
	await expect( payment ).toContainText( 'Variabilní symbol' );
	await expect( payment.locator( '.vvoleman-order-payment__qr img' ) ).toBeVisible();
	await expect( page.locator( '.annalou-thanks__summary' ) ).toContainText( 'Petra Malá' );
} );

test( 'mini košík: prázdný a po přidání poukazu', async ( { page } ) => {
	await page.goto( '/' );
	await page.click( '.wc-block-mini-cart__button' );
	const drawer = page.locator( '.wc-block-mini-cart__drawer' );
	await expect( drawer.locator( '.annalou-cart-empty' ) ).toContainText( 'Košík je zatím prázdný' );
	await expect( drawer.locator( '.wc-block-mini-cart__shopping-button' ) ).toHaveText( 'Vybrat poukaz' );

	await page.goto( '/product/thajska-olejova-masaz/' );
	await page.locator( '.annalou-tile' ).nth( 1 ).click();
	await page.fill( '#vvoleman-recipient', 'Jana Nováková' );
	await Promise.all( [ page.waitForLoadState( 'networkidle' ), page.click( '.single_add_to_cart_button' ) ] );

	await page.goto( '/' );
	await page.click( '.wc-block-mini-cart__button' );
	await expect( drawer.locator( '.wc-block-mini-cart__title' ) ).toHaveText( /Košík\s*\(1\)/ );
	await expect( drawer.locator( '.wc-block-components-product-details__pro-koho' ) ).toContainText( 'Jana Nováková' );
	await expect( drawer.locator( '.wc-block-mini-cart__footer-subtotal' ) ).toContainText( 'Celkem' );
	await expect( drawer.locator( '.wc-block-mini-cart__footer-checkout' ) ).toHaveText( 'K pokladně' );
	await expect( drawer.locator( '.wc-block-mini-cart__footer-cart' ) ).toHaveText( 'Zobrazit košík' );
	await expect( drawer ).not.toContainText( '·' );
} );

test( 'časté dotazy na detailu produktu z kategorie Masáže', async ( { page } ) => {
	await page.goto( '/product/thajska-olejova-masaz/' );
	const faq = page.locator( '.wp-block-annalou-product-faq' );
	await expect( faq.locator( 'summary' ) ).toHaveCount( 5 );
	await expect( faq.locator( 'details' ).first() ).toHaveAttribute( 'open', '' );

	const validity = faq.locator( 'details', { hasText: 'Jak dlouho poukaz platí?' } );
	await validity.locator( 'summary' ).click();
	await expect( validity ).toContainText( '12 měsíců od zaplacení' );
	await expect( faq ).not.toContainText( /\{(validity|phone)\}/ );
} );
