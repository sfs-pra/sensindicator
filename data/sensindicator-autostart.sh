#!/bin/bash
# Launch sensindicator instances marked with autostart=true.
# Instances are started in alphabetical order by display_name,
# so tray icon order matches the name sort order.

set -euo pipefail

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/sensindicator/instances"
[ -d "$CONFIG_DIR" ] || exit 0

records=""

for ini in "$CONFIG_DIR"/*.ini; do
	[ -f "$ini" ] || continue

	autostart=$(awk -F= '/^autostart[[:space:]]*=/{gsub(/[[:space:]]+/, "", $2); print tolower($2); exit}' "$ini")
	[ "$autostart" = "true" ] || continue

	name=$(awk -F= '/^name[[:space:]]*=/{sub(/^[[:space:]]*/, "", $2); print $2; exit}' "$ini")
	instance_id=$(basename "$ini" .ini)
	records+="${name}|${instance_id}"$'\n'
done

[ -n "$records" ] || exit 0

while IFS= read -r record; do
	[ -n "$record" ] || continue
	instance_id="${record#*|}"
	sensindicator --instance "$instance_id" &
	sleep 0.3
done < <(printf '%s' "$records" | sort -t'|' -k1,1)
