#!/usr/bin/env bash
# Úlohy na pozadí (WP-Cron a Action Scheduler) každou minutu. Běží ve službě cron.
# WordPress si je jinak spouští požadavkem na WP_URL, ten ale z kontejneru na localhost:8080 nedosáhne.
set -uo pipefail
cd /var/www/html

# Čekání na pozadí, aby `make stop` nečekal na konec minuty.
trap 'exit 0' TERM INT

while true; do
  # Do prvního `make seed` není co spouštět.
  if wp core is-installed 2>/dev/null; then
    # Action Scheduler má ve WP-Cronu vlastní úlohu (action_scheduler_run_queue, každou minutu).
    wp cron event run --due-now --quiet || echo "WP-Cron skončil chybou." >&2
  fi
  sleep 60 &
  wait $!
done
