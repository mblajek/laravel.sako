# Laravel SAKO: budowanie. Prekompilator w wersji 0 to `cat` (pomysł 0 z planu).
# Program główny SAKO musi być ciągły, więc kernel jest sklejany z kawałków:
#   1-head + migracje (framework i aplikacji, po nazwie pliku) + 2-http + api.sako
#   + 3-tail + console.sako + 4-end                                        -> var/build/kernel.sako
#   framework/*.sako, framework/models/*.sako        -> var/build/framework.sako
#   modele, kontrolery, bramki i komendy aplikacji   -> var/build/app.sako
# Kod aplikacji: app/ (osobne repozytorium), a bez niego example/.
# make test: to samo plus testy z framework/tests i $(SRC)/tests -> ./application-dev
# z bębnem tylko w pamięci (każde uruchomienie to RefreshDatabase).

SRC  ?= $(if $(wildcard app/api.sako),app,example)
SAKO ?= sako
B    := var/build
# Migracje frameworka i aplikacji razem, po nazwie pliku (data na początku), jak w Laravelu.
MIGRATIONS := $(shell ls framework/database/migrations/*.sako $(SRC)/database/migrations/*.sako 2>/dev/null \
                | awk -F/ '{ print $$NF " " $$0 }' | sort | cut -d' ' -f2)
KERNEL := framework/kernel/1-head.sako $(B)/migrations.sako framework/kernel/2-http.sako $(SRC)/api.sako \
          framework/kernel/3-tail.sako $(wildcard $(SRC)/console.sako) framework/kernel/4-end.sako
TESTS  := $(wildcard framework/tests/*.sako $(SRC)/tests/*.sako)

.PHONY: up down bash build example test

up:
	APP_UID=$$(id -u) APP_GID=$$(id -g) docker compose up -d --build

down:
	docker compose down

bash:
	docker compose exec -u $$(id -u):$$(id -g) laravel bash

build:
	@mkdir -p $(B) var/log var/tmp
	awk -v subs=$(B)/migration-names.sako -f framework/cgi/migrations.awk $(MIGRATIONS) > $(B)/migrations.sako
	cat $(KERNEL) framework/kernel/5-no-tests.sako > $(B)/kernel.sako
	cat framework/*.sako framework/models/*.sako > $(B)/framework.sako
	cat $(wildcard $(SRC)/models/*.sako $(SRC)/controllers/*.sako $(SRC)/gates/*.sako $(SRC)/commands/*.sako) > $(B)/app.sako
	cat $(B)/kernel.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako > $(B)/build.sako
	echo KONIEC >> $(B)/build.sako
	$(SAKO) -m sako.ini -z application $(B)/build.sako
	rm -rf public/resources
	if [ -d $(SRC)/resources ]; then cp -r $(SRC)/resources public/resources; fi

example:
	$(MAKE) build SRC=example

test: build
	@awk -f framework/cgi/tests.awk $(TESTS) > $(B)/tests.sako
	@cat $(KERNEL) $(B)/tests.sako $(B)/framework.sako $(B)/app.sako $(B)/migration-names.sako $(TESTS) > $(B)/build-dev.sako
	@echo KONIEC >> $(B)/build-dev.sako
	@printf 'beben = 64k\n' > $(B)/sako-dev.ini
	@$(SAKO) -m $(B)/sako-dev.ini -z application-dev $(B)/build-dev.sako
	@echo TEST | ./application-dev | awk -v raw=1 -f framework/cgi/decode.awk | tee $(B)/test.out
	@! grep -q ' failed' $(B)/test.out
