# Laravel SAKO: the build. A SAKO main program must be contiguous, so the kernel is glued together:
#   1-head + database/migrations (by file name, wrapped by the migrator) + 2-http
#   + routes/api.sako + 3-tail + routes/console.sako + 4-end + 5-no-tests -> bootstrap/cache/kernel.sako
#   framework/*.sako, framework/models/*.sako                              -> bootstrap/cache/framework.sako
#   app/Models, app/Http/Controllers, app/Policies, app/Console/Commands   -> bootstrap/cache/app.sako
# make test: the same plus framework/tests and tests/Feature -> ./application-dev, with sako-dev.ini
# embedded (its own drum database/beben-dev.bin and tape storage/logs/laravel-dev.tape).
# sakosan runs make build before every command, so build only does work when a source changed,
# and the new ./application replaces the old one by a rename (a running index.cgi keeps the old).

SAKO ?= sako
B    := bootstrap/cache
# Migrations ordered by file name (date first), as in Laravel.
MIGRATIONS := $(sort $(wildcard database/migrations/*.sako))
KERNEL := framework/kernel/1-head.sako $(B)/migrations.sako framework/kernel/2-http.sako routes/api.sako \
          framework/kernel/3-tail.sako $(wildcard routes/console.sako) framework/kernel/4-end.sako
APP    := $(wildcard app/Models/*.sako app/Http/Controllers/*.sako app/Policies/*.sako app/Console/Commands/*.sako)
TESTS  := $(wildcard framework/tests/*.sako tests/Feature/*.sako tests/Unit/*.sako)
# What ./application is built from: the framework's and the app's SAKO and awk files (not tests),
# the machine and this Makefile. Directories too, so a new or deleted model or migration counts.
SOURCES := $(shell find framework app routes database/migrations -mindepth 1 \( -name tests -o -name .git \) -prune \
             -o \( -type d -o -name '*.sako' -o -name '*.awk' \) -print) database/migrations sako.ini Makefile
# The front end (served at /app): resources/views, js and css, copied to public/build like Vite's output
ASSETS := $(wildcard resources/views/* resources/js/* resources/css/*)

.PHONY: up down bash build test

up:
	APP_UID=$$(id -u) APP_GID=$$(id -g) docker compose up -d --build

down:
	docker compose down

bash:
	docker compose exec -u $$(id -u):$$(id -g) laravel bash

build: application public/build

application: $(SOURCES)
	@mkdir -p $(B) storage/logs storage/framework/tmp
	awk -v subs=$(B)/migration-names.sako -f framework/cgi/migrations.awk $(MIGRATIONS) > $(B)/migrations.sako
	cat $(KERNEL) framework/kernel/5-no-tests.sako > $(B)/kernel.sako
	cat framework/*.sako framework/models/*.sako > $(B)/framework.sako
	cat $(APP) > $(B)/app.sako
	awk -f framework/cgi/names.awk $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako > $(B)/taken-names.sako
	cat $(B)/kernel.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(B)/taken-names.sako > $(B)/build.sako
	echo KONIEC >> $(B)/build.sako
	$(SAKO) -m sako.ini -z $(B)/application.new $(B)/build.sako
	mv -f $(B)/application.new application

# Swapped in whole, not deleted and copied in place (a page being loaded keeps the old files)
public/build: $(ASSETS) $(wildcard resources/views resources/js resources/css)
	rm -rf public/build.new public/build.old
	mkdir -p public/build.new/js public/build.new/css
	if [ -d resources/views ]; then cp -r resources/views/. public/build.new/; fi
	if [ -d resources/js ]; then cp -r resources/js/. public/build.new/js/; fi
	if [ -d resources/css ]; then cp -r resources/css/. public/build.new/css/; fi
	if [ -d public/build ]; then mv public/build public/build.old; fi
	mv public/build.new public/build
	rm -rf public/build.old

test: build
	@awk -f framework/cgi/tests.awk $(TESTS) > $(B)/tests.sako
	@cat $(KERNEL) $(B)/tests.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(B)/taken-names.sako $(TESTS) > $(B)/build-dev.sako
	@echo KONIEC >> $(B)/build-dev.sako
	@$(SAKO) -m sako-dev.ini -z application-dev $(B)/build-dev.sako
	@echo TEST | ./application-dev | awk -v raw=1 -f framework/cgi/decode.awk | tee $(B)/test.out
	@! grep -q ' failed' $(B)/test.out
