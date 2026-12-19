// @ts-check
const { defineConfig } = require( '@playwright/test' );

module.exports = defineConfig( {
	testDir: './specs',
	timeout: 30_000,
	reporter: [ [ 'list' ] ],
	use: {
		baseURL: process.env.WP_URL || 'http://localhost:8080',
		trace: 'off',
		locale: 'cs-CZ',
		launchOptions: process.env.PW_CHROMIUM_PATH ? { executablePath: process.env.PW_CHROMIUM_PATH } : {},
	},
} );
