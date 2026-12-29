// @ts-check
const { test, expect } = require( '@playwright/test' );

// Vysoká patička je na všech šablonách stejná, i tam, kde dřív byl jen řádek s odkazy.
for ( const path of [ '/', '/cenik/', '/kontakt/', '/kosik/', '/product/thajska-olejova-masaz/' ] ) {
	test( `patička: ${ path }`, async ( { page } ) => {
		await page.goto( path );
		const footer = page.locator( 'footer.vt-footer' );

		await expect( footer ).toHaveCount( 1 );
		await expect( footer.getByRole( 'heading', { name: 'Zůstaňte v kontaktu' } ) ).toBeVisible();
		await expect( footer.locator( '.vc-contact__phone a' ) ).toHaveAttribute( 'href', /^tel:/ );
		await expect( footer.locator( '.vc-hours tr' ) ).not.toHaveCount( 0 );
		await expect( footer.getByRole( 'link', { name: 'Rezervovat termín' } ) ).toHaveAttribute( 'href', /^https?:/ );
		await expect( footer.getByRole( 'link', { name: 'Ukázat na mapě' } ) ).toHaveAttribute( 'href', /^https?:/ );
		await expect( footer.getByRole( 'link', { name: 'Ochrana osobních údajů' } ) ).toBeVisible();
	} );
}

test( 'patička: odkazy vedou na existující stránky', async ( { page, request } ) => {
	await page.goto( '/' );
	const urls = await page.locator( '.vt-footer__nav a:not([target]), .vt-footer__legal a' ).evaluateAll( ( links ) => links.map( ( link ) => link.href ) );

	expect( urls.length ).toBe( 11 );
	for ( const url of urls ) {
		expect( ( await request.get( url ) ).status(), url ).toBe( 200 );
	}
} );

test( 'patička: odkaz na odstoupení od smlouvy otevře český formulář', async ( { page } ) => {
	await page.goto( '/' );
	await page.locator( '.vt-footer__legal' ).getByRole( 'link', { name: 'Odstoupit od smlouvy' } ).click();

	await expect( page ).toHaveURL( /\/odstoupeni-od-smlouvy\/$/ );
	const form = page.locator( 'form.order-withdrawal-request' );
	await expect( form ).toHaveCount( 1 );
	await expect( form ).toContainText( 'Číslo objednávky' );
	await expect( form.getByRole( 'button', { name: 'Potvrdit odstoupení od smlouvy' } ) ).toBeVisible();
} );
