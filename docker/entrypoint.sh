#!/bin/sh
# Laravel SAKO: Apache runs CGI as the owner of the host's files (APP_UID/APP_GID),
# which needs an entry in /etc/passwd. make up passes the user's ids; without them (a plain
# docker compose up) they come from the owner of the mounted project, so storage/ and the drum
# stay writable. Root (a mount that shows no owner) falls back to 1000: Apache will not run as root.
set -e
if [ -z "$APP_UID" ]; then APP_UID=$(stat -c %u /var/www/laravel); fi
if [ -z "$APP_GID" ]; then APP_GID=$(stat -c %g /var/www/laravel); fi
if [ "$APP_UID" = 0 ]; then APP_UID=1000; fi
if [ "$APP_GID" = 0 ]; then APP_GID=1000; fi
export APP_UID APP_GID
getent group "$APP_GID" >/dev/null || groupadd -g "$APP_GID" laravel
# A home directory outside the project (otherwise make bash leaves .bash_history in the repo).
getent passwd "$APP_UID" >/dev/null || useradd -u "$APP_UID" -g "$APP_GID" -m -d /home/laravel laravel
exec httpd-foreground "$@"
