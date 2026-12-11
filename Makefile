# Laravel SAKO: the build. The program is split into chapters (ROZDZIAL), because under the ZAM-41
# compiler (sako -k) every chapter has to fit in memory with its code and blocks [G 211]:
#   0  framework/kernel/0-entry.sako: the operator's command, the HTTP request onto the drum,
#      route stubs (bootstrap/cache/route-stubs.sako) pick the route's chapter; 404, 405, /, /up
#   1  framework/kernel/1-console.sako: sakosan commands (+ routes/console.sako, route:list)
#   2  framework/kernel/2-migrate.sako: migrate (+ database/migrations wrapped by the migrator)
#   10+ routes/api.sako, a chapter per "K) #CHAPTER" group (framework/kernel/3-http.sako template)
#   60 framework/kernel/9-no-tests.sako; in ./application-dev the tests, a chapter per file
# A chapter has its own subroutines [G 212]: chapters.awk gives each one exactly what it reaches
# from framework/, app/ and the generated pieces. Everything is glued into bootstrap/cache/build.sako.
# make test: the tests from framework/tests and tests/Feature -> ./application-dev, with sako-dev.ini
# embedded (its own drum database/beben-dev.bin and tapes storage/logs/laravel-dev*.tape).
# sakosan runs make build before every command, so build only does work when a source changed,
# and the new ./application replaces the old one by a rename (a running index.cgi keeps the old).

SAKO ?= sako
# -k: ./application and ./application-dev hold ZAM-41 machine code from the sako.rs compiler
# (sako -z -k: no parsing at start). make build SAKO_FLAGS= builds the interpreted version.
SAKO_FLAGS ?= -k
B    := bootstrap/cache
# Migrations ordered by file name (date first), as in Laravel.
MIGRATIONS := $(sort $(wildcard database/migrations/*.sako))
LIBS   := $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(B)/taken-names.sako
# database/schema: old table layouts (model snapshots) that migrations converting rows read from
APP    := $(wildcard app/Models/*.sako app/Http/Controllers/*.sako app/Policies/*.sako app/Console/Commands/*.sako \
            database/schema/*.sako)
TESTS  := $(wildcard framework/tests/*.sako tests/Feature/*.sako tests/Unit/*.sako)
# What ./application is built from: the framework's and the app's SAKO and awk files (not tests),
# the machine and this Makefile. Directories too, so a new or deleted model or migration counts.
SOURCES := $(shell find framework app routes database/migrations database/schema -mindepth 1 \( -name tests -o -name .git \) -prune \
             -o \( -type d -o -name '*.sako' -o -name '*.awk' \) -print 2>/dev/null) database/migrations sako.ini Makefile
# The front end (served at /app): resources/views, js and css, copied to public/build like Vite's output
ASSETS := $(wildcard resources/views/* resources/js/* resources/css/*)

.PHONY: up down bash build test stan FORCE

up:
	APP_UID=$$(id -u) APP_GID=$$(id -g) docker compose up -d --build

down:
	docker compose down

bash:
	docker compose exec -u $$(id -u):$$(id -g) laravel bash

# No sako on the host (only Docker, as in the README): build and test run in the container, like
# sakosan does. Inside the container sako is on the PATH, so the rules after "else" apply there.
ifeq ($(shell command -v $(SAKO) 2>/dev/null),)
build test stan:
	docker compose exec -T -u $$(id -u):$$(id -g) laravel make -s $@ SAKO_FLAGS='$(SAKO_FLAGS)'
else
build: application public/build

test: build
	@awk -f framework/cgi/tests.awk $(TESTS) > $(B)/tests.sako
	@cat $(B)/chapters.sako $(B)/tests.sako > $(B)/mains-dev.sako
	@awk -v mains=$(B)/mains-dev.sako -f framework/cgi/chapters.awk $(LIBS) $(TESTS) > $(B)/build-dev.sako
	@$(SAKO) $(SAKO_FLAGS) -m sako-dev.ini -z application-dev $(B)/build-dev.sako
	@echo TEST | ./application-dev | awk -v raw=1 -f framework/cgi/decode.awk | tee $(B)/test.out
	@! grep -q ' failed' $(B)/test.out

# sakostan (framework/kernel/stan.sako; KW6-TEKSTY-SAKOSTAN.md in the workspace) checks every SAKO
# source for characters outside KW6 and every K)◊T text against the TABLICA numbers under it.
# Input as in sako.rs 1.1.x: every byte a number on its own line, -1 at the end; each file comes
# after a line with byte 0 and the file's name. Until 1.1.x, od and awk turn the files into numbers.
stan: $(B)/sakostan
	@for f in $(STAN_FILES); do printf '\000%s\n' "$$f"; cat "$$f"; done | od -An -v -tu1 | \
	    awk '{ for (i = 1; i <= NF; i++) print $$i } END { print -1 }' | $(B)/sakostan | \
	    awk -v raw=1 -f framework/cgi/decode.awk
endif

STAN_FILES = $(sort $(shell find framework app routes database tests -name '*.sako'))

# A program of its own, built from the same framework sources as ./application (chapters.awk takes
# only what the main program reaches), with its own machine: sakostan.ini has no drum.
$(B)/sakostan: $(SOURCES) sakostan.ini $(B)/flags
	@mkdir -p $(B)
	cat framework/*.sako framework/models/*.sako > $(B)/stan-lib.sako
	{ echo ROZDZIAL 0; cat framework/kernel/stan.sako; } > $(B)/stan-main.sako
	awk -v mains=$(B)/stan-main.sako -f framework/cgi/chapters.awk $(B)/stan-lib.sako > $(B)/stan.sako
	$(SAKO) $(SAKO_FLAGS) -m sakostan.ini -z $@ $(B)/stan.sako

# the flags are part of the build: switching between -k and the interpreter rebuilds
$(B)/flags: FORCE
	@mkdir -p $(B)
	@echo '$(SAKO_FLAGS)' | cmp -s - $@ || echo '$(SAKO_FLAGS)' > $@

application: $(SOURCES) $(B)/flags
	@mkdir -p $(B) storage/logs storage/framework/tmp
	awk -v subs=$(B)/migration-names.sako -f framework/cgi/migrations.awk $(MIGRATIONS) > $(B)/migrations.sako
	cat framework/*.sako framework/models/*.sako > $(B)/framework.sako
	cat $(APP) > $(B)/app.sako
	awk -f framework/cgi/names.awk $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako > $(B)/taken-names.sako
	awk -f framework/cgi/models.awk framework/models/*.sako app/Models/*.sako > $(B)/upgrade-models.sako
	awk -v stubs=$(B)/route-stubs.sako -v tpl=framework/kernel/3-http.sako -f framework/cgi/routes.awk \
	    routes/api.sako > $(B)/http-chapters.sako
	{ echo ROZDZIAL 0; awk -f framework/cgi/include.awk framework/kernel/0-entry.sako; \
	  echo ROZDZIAL 1; awk -f framework/cgi/include.awk framework/kernel/1-console.sako; \
	  echo ROZDZIAL 2; awk -f framework/cgi/include.awk framework/kernel/2-migrate.sako; \
	  cat $(B)/http-chapters.sako; } > $(B)/chapters.sako
	{ cat $(B)/chapters.sako; echo ROZDZIAL 60; cat framework/kernel/9-no-tests.sako; } > $(B)/mains.sako
	awk -v mains=$(B)/mains.sako -f framework/cgi/chapters.awk $(LIBS) > $(B)/build.sako
	$(SAKO) $(SAKO_FLAGS) -m sako.ini -z $(B)/application.new $(B)/build.sako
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
