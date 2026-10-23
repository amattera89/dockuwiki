#!/bin/sh
set -u

trap 'exit 0' HUP INT TERM

while :; do
    echo "Backup service sleeping for 1 hour"
    sleep 3600 &
    wait $! || exit 0
    if ! /home/wiki/backup_once.sh; then
        echo "Backup failed; another attempt will run in 1 hour" >&2
    fi
done
