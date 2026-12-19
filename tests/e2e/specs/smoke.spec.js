// @ts-check
const { test, expect } = require( '@playwright/test' );

test( 'homepage vykreslí hero s obloukem', async ( { page } ) => {
	await page.goto( '/' );
	const hero = page.locator( '.wp-block-vvoleman-theme-hero' );
	await expect( hero ).toBeVisible();
	await expect( hero.locator( 'h1' ) ).not.toBeEmpty();
	await expect( hero.locator( '.vt-hero__arc' ) ).toBeAttached();
} );

test( 'údaje provozovny z vvoleman-core v horní liště a patičce', async ( { page } ) => {
	await page.goto( '/' );
	await expect( page.locator( '.wp-block-vvoleman-core-topbar' ) ).toContainText( '725 281 398' );
	await expect( page.locator( '.wp-block-vvoleman-core-contact-card' ).first() ).toContainText( 'Mírové náměstí 33' );
} );

test( 'bezpečnostní hlavičky a skrytí uživatelů', async ( { request } ) => {
	const home = await request.get( '/' );
	expect( home.headers()[ 'x-content-type-options' ] ).toBe( 'nosniff' );
	expect( home.headers()[ 'x-frame-options' ] ).toBe( 'SAMEORIGIN' );
	expect( home.headers()[ 'referrer-policy' ] ).toBe( 'strict-origin-when-cross-origin' );

	const users = await request.get( '/?rest_route=/wp/v2/users' );
	expect( users.status() ).toBe( 404 );

	const author = await request.get( '/?author=1', { maxRedirects: 0 } );
	expect( author.status() ).toBe( 301 );
} );

test( 'Mailpit běží', async ( { request } ) => {
	const res = await request.get( ( process.env.MAILPIT_URL || 'http://localhost:8025' ) + '/api/v1/info' );
	expect( res.ok() ).toBeTruthy();
} );
