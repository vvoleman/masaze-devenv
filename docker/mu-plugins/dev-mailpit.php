<?php
/**
 * Plugin Name: Dev: e-maily do Mailpitu
 * Description: Jen pro lokální vývoj. Všechny e-maily posílá do Mailpitu (http://localhost:8025).
 */

declare(strict_types=1);

if ( 'local' !== wp_get_environment_type() ) {
	return;
}

add_action(
	'phpmailer_init',
	static function ( $phpmailer ): void {
		$phpmailer->isSMTP();
		$phpmailer->Host     = 'mailpit';
		$phpmailer->Port     = 1025;
		$phpmailer->SMTPAuth = false;
	}
);
