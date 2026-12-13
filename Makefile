# Laravel SAKO: the build. The program is split into chapters (ROZDZIAL), because under the ZAM-41
# compiler (sako -k) every chapter has to fit in memory with its code and blocks [G 211]:
#   0  framework/kernel/0-entry.sako: the operator's command, the HTTP request onto the drum,
#      route stubs (bootstrap/cache/route-stubs.sako) pick the route's chapter; 404, 405, /, /up
#   1  framework/kernel/1-console.sako: sakosan commands (+ routes/console.sako, route:list)
#   2  framework/kernel/2-migrate.sako: migrate (+ database/migrations wrapped by the migrator)
#   10+ routes/api.sako, a chapter per "K)◊CHAPTER" group (framework/kernel/3-http.sako template)
#   60 framework/kernel/9-no-tests.sako; in ./application-dev the tests, a chapter per file
# A chapter has its own subroutines [G 212]: chapters.awk gives each one exactly what it reaches
# from framework/, app/ and the generated pieces. Everything is glued into bootstrap/cache/build.sako.
# Generators in SAKO: sakoblade (the views) and sakobuild (framework/kernel/build.sako: taken names
# for make:model, the models' v3 upgrade calls and field maps, the test chapters); in awk still:
# chapters.awk, routes.awk, migrations.awk, include.awk.
# make test: the tests from framework/tests and tests/Feature -> ./application-dev, with sako-dev.ini
# embedded (its own drum database/beben-dev.bin and tapes storage/logs/laravel-dev*.tape).
# sakosan runs make build before every command, so build only does work when a source changed,
# and the new ./application replaces the old one by a rename (a running index.cgi keeps the old).

# sako: bin/sako, the version this repository pins (SAKO_REF in docker/Dockerfile: the same static
# binary as in the container image, make sako builds it with Docker), else sako on the PATH, else
# (only Docker, as in the README) build and test run in the container. Another version than the
# pinned one gets a warning; the version is part of the build (bootstrap/cache/flags).
SAKO ?= $(if $(wildcard bin/sako),bin/sako,sako)
SAKO_PIN := $(shell sed -n 's/^ARG SAKO_REF=v//p' docker/Dockerfile)
SAKO_VERSION := $(shell $(SAKO) --wersja 2>/dev/null)
$(if $(and $(SAKO_VERSION),$(filter-out $(SAKO_PIN),$(SAKO_VERSION))),$(warning sako $(SAKO_VERSION) ($(SAKO)), \
    but this repository pins $(SAKO_PIN): make sako puts that one into bin/sako))
# -k: ./application and ./application-dev hold ZAM-41 machine code from the sako.rs compiler
# (sako -z -k: no parsing at start). make build SAKO_FLAGS= builds the interpreted version.
SAKO_FLAGS ?= -k
B    := bootstrap/cache
# Migrations ordered by file name (date first), as in Laravel.
MIGRATIONS := $(sort $(wildcard database/migrations/*.sako))
LIBS   := $(B)/framework.sako $(B)/app.sako $(B)/views.sako $(B)/model-maps.sako $(B)/migration-names.sako \
          $(B)/taken-names.sako
# database/schema: old table layouts (model snapshots) that migrations converting rows read from
APP    := $(wildcard app/Models/*.sako app/Http/Controllers/*.sako app/Policies/*.sako app/Console/Commands/*.sako \
            database/schema/*.sako)
TESTS  := $(wildcard framework/tests/*.sako tests/Feature/*.sako tests/Unit/*.sako)
# What ./application is built from: the framework's and the app's SAKO and awk files (not tests),
# the machine and this Makefile. Directories too, so a new or deleted model or migration counts.
SOURCES := $(shell find framework app routes database/migrations database/schema -mindepth 1 \( -name tests -o -name .git \) -prune \
             -o \( -type d -o -name '*.sako' -o -name '*.awk' \) -print 2>/dev/null) database/migrations sako.ini Makefile
# The front end (served at /app): resources/views, js and css, copied to public/build like Vite's output
ASSETS := $(filter-out %.blade.html,$(wildcard resources/views/* resources/js/* resources/css/*))
# Views (like Blade): resources/views/*.blade.html, compiled by sakoblade into $(B)/views.sako
VIEWS  := $(sort $(wildcard resources/views/*.blade.html))

# Files as numbers for the SAKO tools (sakostan, sakoblade, sakobuild), as in sako.rs 1.1.x: every
# byte a number on its own line, -1 at the end; each file comes after a line with byte 0 and its
# name. A name that is no file (a sakobuild job: names, models, tests) is just that line.
FEED = for f in $(1); do printf '\000%s\n' "$$f"; if [ -f "$$f" ]; then awk 1 "$$f"; fi; done | od -An -v -tu1 | \
    awk '{ for (i = 1; i <= NF; i++) print $$i } END { print -1 }'
# sakobuild: the files it generates come back as zbiory (K)◊Z POCZATEK NAME ... K)◊Z KONIEC), which
# zbiory.awk writes into $(B); any other line that is not empty (BLAD SAKOBUILD) stops the build.
SAKOBUILD = $(call FEED,$(1)) | $(B)/sakobuild > $(B)/sakobuild.out && \
    awk -f framework/cgi/decode.awk $(B)/sakobuild.out | awk -v dir=$(B) -f framework/cgi/zbiory.awk > $(B)/sakobuild.err && \
    if grep . $(B)/sakobuild.err >&2; then exit 1; fi

.PHONY: up down bash build test stan sako FORCE

up:
	APP_UID=$$(id -u) APP_GID=$$(id -g) docker compose up -d --build

down:
	docker compose down

bash:
	docker compose exec -u $$(id -u):$$(id -g) laravel bash

# the pinned sako (SAKO_REF in docker/Dockerfile) into bin/sako; again after SAKO_REF changes
sako:
	docker build -f docker/Dockerfile --target sako-bin --output bin .
	@bin/sako --wersja

# No sako here (no bin/sako, none on the PATH: only Docker, as in the README): build and test run in
# the container, like sakosan does. Inside the container sako is on the PATH (and bin/sako, the same
# static file, is in the mounted repository), so the rules after "else" apply there.
ifeq ($(shell command -v $(SAKO) 2>/dev/null),)
build test stan:
	docker compose exec -T -u $$(id -u):$$(id -g) laravel make -s $@ SAKO_FLAGS='$(SAKO_FLAGS)'
else
build: application public/build

test: build
	@$(call SAKOBUILD,tests $(TESTS))
	@cat $(B)/chapters.sako $(B)/tests.sako > $(B)/mains-dev.sako
	@awk -v mains=$(B)/mains-dev.sako -f framework/cgi/chapters.awk $(LIBS) $(TESTS) > $(B)/build-dev.sako
	@$(SAKO) $(SAKO_FLAGS) -m sako-dev.ini -z application-dev $(B)/build-dev.sako
	@echo TEST | ./application-dev | awk -f framework/cgi/decode.awk | tee $(B)/test.out
	@! grep -q ' failed' $(B)/test.out

# sakostan (framework/kernel/stan.sako; KW6-TEKSTY-SAKOSTAN.md in the workspace) checks every SAKO
# source for characters outside KW6 and every K)◊T text against the TABLICA numbers under it.
# Input as in sako.rs 1.1.x: every byte a number on its own line, -1 at the end; each file comes
# after a line with byte 0 and the file's name. Until 1.1.x, od and awk turn the files into numbers.
stan: $(B)/sakostan $(B)/views.sako
	@$(call FEED,$(STAN_FILES) $(B)/views.sako) | $(B)/sakostan | awk -f framework/cgi/decode.awk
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

# Views: sakoblade (framework/kernel/blade.sako) compiles the templates into SAKO, like Blade
# compiles them into PHP: a subroutine per view, V + the first two letters of its name (welcome ->
# VWE), HTML as K)◊T texts with their TABLICA, {{ A }}, @if and @include as statements. The input
# is the same stream of numbers as sakostan's; a template error ("BLAD WIDOKU") stops the build.
$(B)/views.sako: $(VIEWS) $(B)/sakoblade
	@$(call FEED,$(VIEWS)) | $(B)/sakoblade | awk -f framework/cgi/decode.awk > $@.new
	@if grep ': BLAD WIDOKU' $@.new; then rm -f $@.new; exit 1; fi
	@mv -f $@.new $@

$(B)/sakoblade: $(SOURCES) sakostan.ini $(B)/flags
	@mkdir -p $(B)
	cat framework/*.sako framework/models/*.sako > $(B)/blade-lib.sako
	{ echo ROZDZIAL 0; cat framework/kernel/blade.sako; } > $(B)/blade-main.sako
	awk -v mains=$(B)/blade-main.sako -f framework/cgi/chapters.awk $(B)/blade-lib.sako > $(B)/blade.sako
	$(SAKO) $(SAKO_FLAGS) -m sakostan.ini -z $@ $(B)/blade.sako

# sakobuild: the build's generators in SAKO (framework/kernel/build.sako, framework/build.sako), built
# like sakoblade. Jobs: names (taken-names.sako), models (upgrade-models.sako, model-maps.sako), tests.
$(B)/sakobuild: $(SOURCES) sakostan.ini $(B)/flags
	@mkdir -p $(B)
	cat framework/*.sako framework/models/*.sako > $(B)/sakobuild-lib.sako
	{ echo ROZDZIAL 0; cat framework/kernel/build.sako; } > $(B)/sakobuild-main.sako
	awk -v mains=$(B)/sakobuild-main.sako -f framework/cgi/chapters.awk $(B)/sakobuild-lib.sako > $(B)/sakobuild.sako
	$(SAKO) $(SAKO_FLAGS) -m sakostan.ini -z $@ $(B)/sakobuild.sako

# the flags and the sako version are part of the build: switching between -k and the interpreter,
# or to another sako, rebuilds
$(B)/flags: FORCE
	@mkdir -p $(B)
	@echo '$(SAKO_FLAGS) $(SAKO_VERSION)' | cmp -s - $@ || echo '$(SAKO_FLAGS) $(SAKO_VERSION)' > $@

application: $(SOURCES) $(B)/flags $(B)/views.sako $(B)/sakobuild
	@mkdir -p $(B) storage/logs storage/framework/tmp
	LC_ALL=C awk -v subs=$(B)/migration-names.sako -f framework/cgi/kw6text.awk -f framework/cgi/migrations.awk \
	    $(MIGRATIONS) > $(B)/migrations.sako
	cat framework/*.sako framework/models/*.sako > $(B)/framework.sako
	cat $(APP) > $(B)/app.sako
	@$(call SAKOBUILD,models framework/models/*.sako app/Models/*.sako)
	@$(call SAKOBUILD,names $(B)/framework.sako $(B)/app.sako $(B)/views.sako $(B)/model-maps.sako $(B)/migration-names.sako)
	awk -v stubs=$(B)/route-stubs.sako -v tpl=framework/kernel/3-http.sako -f framework/cgi/routes.awk \
	    routes/api.sako > $(B)/http-chapters.sako
	{ echo ROZDZIAL 0; awk -f framework/cgi/include.awk framework/kernel/0-entry.sako; \
	  echo ROZDZIAL 1; awk -f framework/cgi/include.awk framework/kernel/1-console.sako; \
	  echo ROZDZIAL 2; awk -f framework/cgi/include.awk framework/kernel/2-migrate.sako; \
	  cat $(B)/http-chapters.sako; } > $(B)/chapters.sako
	{ cat $(B)/chapters.sako; echo ROZDZIAL 60; cat framework/kernel/9-no-tests.sako; } > $(B)/mains.sako
	awk -v mains=$(B)/mains.sako -f framework/cgi/chapters.awk $(LIBS) > $(B)/build.sako
# The row pool needs at least MIN_ROWS rows (ROW_COUNT >= MIN_ROWS, DRUM_WORDS from 34368 today): the
# buffer behind it, ROW_BUFFER words a row, holds the request bytes. RCNT and MNRW are their short
# names in the code, set to the numbers in every subroutine that uses them.
	@awk '$$1 == "RCNT" && $$2 == "=" { if (r == "" || $$3 < r) r = $$3 } $$1 == "MNRW" && $$2 == "=" { m = $$3 } \
	    END { if (r == "" || m == "") { print "ROW_COUNT (RCNT) or MIN_ROWS (MNRW) not found in $(B)/build.sako"; exit 1 } \
	          if (r < m + 0) { print "DRUM_WORDS too small: a row pool of " r " rows (ROW_COUNT), but at least " m " (MIN_ROWS): the buffer behind the pool holds the request bytes"; exit 1 } }' $(B)/build.sako >&2
	$(SAKO) $(SAKO_FLAGS) -m sako.ini -z $(B)/application.new $(B)/build.sako
	mv -f $(B)/application.new application

# Swapped in whole, not deleted and copied in place (a page being loaded keeps the old files)
public/build: $(ASSETS) $(wildcard resources/views resources/js resources/css)
	rm -rf public/build.new public/build.old
	mkdir -p public/build.new/js public/build.new/css
	if [ -d resources/views ]; then find resources/views -mindepth 1 -maxdepth 1 ! -name '*.blade.html' -exec cp -r {} public/build.new/ \; ; fi
	if [ -d resources/js ]; then cp -r resources/js/. public/build.new/js/; fi
	if [ -d resources/css ]; then cp -r resources/css/. public/build.new/css/; fi
	if [ -d public/build ]; then mv public/build public/build.old; fi
	mv public/build.new public/build
	rm -rf public/build.old
