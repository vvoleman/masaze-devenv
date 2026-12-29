// @ts-check
const { test, expect } = require( '@playwright/test' );

const mailpit = process.env.MAILPIT_URL || 'http://localhost:8025';

// Produkty ze seedu jsou nastavené jako poukazy a služba cron je po zaplacení vystaví (do dvou minut).
for ( const [ name, slug ] of [ [ 'poukaz', 'medova-masaz-zad' ], [ 'permanentka', 'kraniosakralni-terapie' ] ] ) {
	test( `zaplacená objednávka: ${ name } přijde e-mailem jako PDF`, async ( { page, browser, request } ) => {
		test.setTimeout( 200_000 );
		const email = `${ name }-${ Date.now() }@example.cz`;

		await page.goto( `/product/${ slug }/` );
		await Promise.all( [ page.waitForLoadState( 'networkidle' ), page.click( '.single_add_to_cart_button' ) ] );
		await page.goto( '/pokladna/' );
		await page.fill( '#email', email );
		await page.fill( '#billing-first_name', 'Test' );
		await page.fill( '#billing-last_name', 'Poukaz' );
		await page.check( '.wc-block-checkout__terms input[type=checkbox]' );
		await Promise.all( [ page.waitForURL( /order-received/, { timeout: 30_000 } ), page.click( '.wc-block-components-checkout-place-order-button' ) ] );
		const order = page.url().match( /order-received\/(\d+)/ )?.[ 1 ];

		const admin = await browser.newPage();
		await admin.goto( '/wp-login.php' );
		await admin.fill( '#user_login', process.env.WP_ADMIN_USER || 'admin' );
		await admin.fill( '#user_pass', process.env.WP_ADMIN_PASSWORD || '' );
		await Promise.all( [ admin.waitForURL( /wp-admin/ ), admin.click( '#wp-submit' ) ] );
		await admin.goto( `/wp-admin/admin.php?page=wc-orders&action=edit&id=${ order }` );
		await admin.locator( '#order_status' ).selectOption( 'wc-processing', { force: true } );
		await Promise.all( [ admin.waitForNavigation(), admin.click( 'button.save_order' ) ] );

		const vouchers = async () => {
			const found = await ( await request.get( `${ mailpit }/api/v1/search?query=${ encodeURIComponent( `to:${ email }` ) }` ) ).json();
			return found.messages.filter( ( message ) => message.Subject.startsWith( 'Vaše poukazy' ) ).map( ( message ) => message.Attachments );
		};
		await expect.poll( vouchers, { timeout: 150_000, intervals: [ 5_000 ] } ).toEqual( [ 1 ] );

		await admin.reload();
		await expect( admin.locator( '#vvoleman-vouchers-order code' ) ).toHaveCount( 1 );
		await expect( admin.locator( '#order_status' ) ).toHaveValue( 'wc-completed' );
	} );
}
