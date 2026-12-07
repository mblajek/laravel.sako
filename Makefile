# Laravel SAKO: the build. A SAKO main program must be contiguous, so the kernel is glued together:
#   1-head + migrations (framework and app, by file name, wrapped by the migrator) + 2-http
#   + api.sako + 3-tail + console.sako + 4-end + 5-no-tests            -> var/build/kernel.sako
#   framework/*.sako, framework/models/*.sako           -> var/build/framework.sako
#   the app's models, controllers, gates and commands   -> var/build/app.sako
# Application code: app/ (a separate repository), otherwise example/.
# make test: the same plus the tests from framework/tests and $(SRC)/tests -> ./application-dev
# with sako-dev.ini embedded (its own drum database/beben-dev.bin and tape var/log/laravel-dev.tape).
# sakosan runs make build before every command, so build only does work when a source changed,
# and the new ./application replaces the old one by a rename (a running index.cgi keeps the old).

SRC  ?= $(if $(wildcard app/api.sako),app,example)
SAKO ?= sako
B    := var/build
# Framework and app migrations together, ordered by file name (date first), as in Laravel.
MIGRATIONS := $(shell ls framework/database/migrations/*.sako $(SRC)/database/migrations/*.sako 2>/dev/null \
                | awk -F/ '{ print $$NF " " $$0 }' | sort | cut -d' ' -f2)
KERNEL := framework/kernel/1-head.sako $(B)/migrations.sako framework/kernel/2-http.sako $(SRC)/api.sako \
          framework/kernel/3-tail.sako $(wildcard $(SRC)/console.sako) framework/kernel/4-end.sako
TESTS  := $(wildcard framework/tests/*.sako $(SRC)/tests/*.sako)
# What ./application is built from: the framework's and the app's SAKO and awk files (not tests,
# not resources), the machine and this Makefile. Directories too, so a new or deleted migration counts,
# but not framework/ and example/ themselves (-mindepth 1): "example" is also the target below.
SOURCES := $(shell find framework $(SRC) -mindepth 1 \( -name tests -o -name resources -o -name .git \) -prune \
             -o \( -type d -o -name '*.sako' -o -name '*.awk' \) -print) sako.ini Makefile

.PHONY: up down bash build example test FORCE

up:
	APP_UID=$$(id -u) APP_GID=$$(id -g) docker compose up -d --build

down:
	docker compose down

bash:
	docker compose exec -u $$(id -u):$$(id -g) laravel bash

build: application public/resources

# app/ or example/: switching between them makes no file newer, so the last choice is a file too
$(B)/src: FORCE
	@mkdir -p $(B)
	@echo $(SRC) | cmp -s - $@ || echo $(SRC) > $@

application: $(SOURCES) $(B)/src
	@mkdir -p $(B) var/log var/tmp
	awk -v subs=$(B)/migration-names.sako -f framework/cgi/migrations.awk $(MIGRATIONS) > $(B)/migrations.sako
	cat $(KERNEL) framework/kernel/5-no-tests.sako > $(B)/kernel.sako
	cat framework/*.sako framework/models/*.sako > $(B)/framework.sako
	cat $(wildcard $(SRC)/models/*.sako $(SRC)/controllers/*.sako $(SRC)/gates/*.sako $(SRC)/commands/*.sako) > $(B)/app.sako
	awk -f framework/cgi/names.awk $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako > $(B)/taken-names.sako
	cat $(B)/kernel.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(B)/taken-names.sako > $(B)/build.sako
	echo KONIEC >> $(B)/build.sako
	$(SAKO) -m sako.ini -z $(B)/application.new $(B)/build.sako
	mv -f $(B)/application.new application

# The SPA from the app (served at /app): swapped in whole, not deleted and copied in place
public/resources: $(wildcard $(SRC)/resources $(SRC)/resources/*) $(B)/src
	rm -rf public/resources.new public/resources.old
	if [ -d $(SRC)/resources ]; then cp -r $(SRC)/resources public/resources.new; fi
	if [ -d public/resources ]; then mv public/resources public/resources.old; fi
	if [ -d public/resources.new ]; then mv public/resources.new public/resources; fi
	rm -rf public/resources.old

example:
	$(MAKE) build SRC=example

test: build
	@awk -f framework/cgi/tests.awk $(TESTS) > $(B)/tests.sako
	@cat $(KERNEL) $(B)/tests.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(B)/taken-names.sako $(TESTS) > $(B)/build-dev.sako
	@echo KONIEC >> $(B)/build-dev.sako
	@$(SAKO) -m sako-dev.ini -z application-dev $(B)/build-dev.sako
	@echo TEST | ./application-dev | awk -v raw=1 -f framework/cgi/decode.awk | tee $(B)/test.out
	@! grep -q ' failed' $(B)/test.out
