#!/bin/sh
# Laravel SAKO: Apache uruchamia CGI jako właściciel plików z hosta (APP_UID/APP_GID),
# a do tego potrzebuje wpisu w /etc/passwd.
set -e
getent group "$APP_GID" >/dev/null || groupadd -g "$APP_GID" laravel
getent passwd "$APP_UID" >/dev/null || useradd -u "$APP_UID" -g "$APP_GID" -M -d /var/www/laravel laravel
exec httpd-foreground "$@"
