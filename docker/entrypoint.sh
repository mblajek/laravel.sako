#!/bin/sh
# Laravel SAKO: Apache runs CGI as the owner of the host's files (APP_UID/APP_GID),
# which needs an entry in /etc/passwd.
set -e
getent group "$APP_GID" >/dev/null || groupadd -g "$APP_GID" laravel
# A home directory outside the project (otherwise make bash leaves .bash_history in the repo).
getent passwd "$APP_UID" >/dev/null || useradd -u "$APP_UID" -g "$APP_GID" -m -d /home/laravel laravel
exec httpd-foreground "$@"
