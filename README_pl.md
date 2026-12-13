# Laravel SAKO

*[English version](README.md)*

REST API we frameworku inspirowanym Laravelem, napisanym w **SAKO** (System Automatycznego KOdowania, Polska 1959–1972, dialekt ZAM-41) i uruchamianym na interpreterze [sako.rs](https://github.com/mblajek/sako.rs). Baza danych leży na bębnie magnetycznym, log na taśmie, a serwerem jest Apache przez CGI.

```bash
make up                  # Apache + sako w kontenerze, http://localhost:7683
./sakosan migrate        # tabele na bębnie
./sakosan route:list
curl -X POST localhost:7683/api/users -d '{"name":"Ada","email":"ada@zam41.pl","password":"bęben1962"}'
curl -X POST localhost:7683/api/login -d '{"email":"ada@zam41.pl","password":"bęben1962"}'
# {"data":{"id":1,"userId":1},"token":"1|10673-2051257"}       (Twój token będzie inny)
curl -X POST localhost:7683/api/tasks -H 'Authorization: Bearer 1|10673-2051257' \
     -d '{"title":"Port Laravela – ZAM-41","minutes":150}'
```

```json
{"data":{"id":1,"title":"Port Laravela – ZAM-41","done":false,"minutes":150,"userId":1,…}}
```

Albo otwórz http://localhost:7683/app, załóż konto i dodawaj zadania tam.

## Co działa

- `GET /api/tasks`, `GET /api/tasks/{id}`, `POST`, `PATCH` (tylko przysłane pola), `PUT`, `DELETE`.
- Route model binding: `/api/tasks/77` → `404 {"message":"No query results for model [App\\Models\\Task] 77"}`. Gość dostaje 401 jeszcze przed szukaniem obiektu (middleware `auth` przed `SubstituteBindings`), więc nie da się sprawdzić, które id istnieją.
- 404 i 405 z komunikatami jak w Laravelu (POST na `/api/tasks/12` to 405, bo store nie ma `{id}`), `400 Malformed JSON.`
- Walidacja z opisu modelu (typ, długość, wymagane, nullable, min, max), wszystkie pola naraz, jak w Laravelu: `422 {"message":"The title field is required. (and 2 more errors)","errors":{"title":["The title field is required."],"done":["The done field must be true or false."],"minutes":["The minutes field must be an integer."]}}`, po jednym komunikacie na pole (pierwsza niespełniona reguła). Pusty napis to null (`ConvertEmptyStringsToNull`). Kolumna nullable przyjmuje null (i jest null, gdy przy tworzeniu jej nie ma); każda inna odpowiada na null `is required.`, gdy jest wymagana, a inaczej regułą swojego typu (`must be an integer.`). Null nie zajmuje miejsca w żadnym typie. Bool przyjmuje `true`, `false`, `1` i `0` (`The done field must be true or false.`). Decimal przyjmuje liczbę albo napis z najwyżej 2 miejscami po przecinku (`The price field must have 0-2 decimal places.`), data tylko istniejące `"RRRR-MM-DD"` (`The due on field must be a valid date.`).
- Jedna linia na endpoint, z bramką uprawnień (`PUB`, `ATH`, `SLF`, w przykładzie `TOW`, `ISA`, `UPL`) → 401 `Unauthenticated.` / 403 `This action is unauthorized.`
- Query builder `DBQ`/`DBW`/`DBO`/`DBG`, eager loading (`with('admin')` jednym przeglądem bębna na stronę) i `withCount('tasks')`, także z `where`, oraz `withSum` (zadania do zrobienia i ich minuty) i `withExists('admin')` (rola, bool). Ich wyniki to pola wyliczane modelu (`FILL=3`, po słowie, bool to dwa bity): zanim zapytanie ruszy, dostają je wszystkie wiersze w jednym przeglądzie dzieci, więc sortują się i filtrują jak każde pole (`?sort=-todoMinutes`, `?sort=-isAdmin&filter[isAdmin]=true`) i nie potrzebują listy w pamięci. Nowe pole wyliczane zmienia układ wiersza, więc przychodzi z migracją (`2026_12_13_120000_add_is_admin_to_users_table`), a dopóki ta migracja nie przejdzie, każde żądanie HTTP dostaje 503 z `Run ./sakosan migrate`: mapa pól tabeli na bębnie (zapisuje ją `migrate`) różni się od tej z modelu (`MAPS_MATCH`, generowane przez `sakobuild`), więc stare wiersze nigdy nie są czytane ani pisane w nowym układzie. JSON pokazuje je tylko w żądaniu, które je wyliczyło, tak jak w Laravelu `tasks_count` jest dopiero po `withCount`.
- Klucze obce: drugi wymiar pola całkowitego to numer tabeli rodzica. `W=1` to `foreignId()->constrained()->restrictOnDelete()`, a `W=-1` to `cascadeOnDelete()`. Daje to regułę `exists` (`The selected user id is invalid.`). `DELETE` rodzica, na którego wskazuje klucz z restrict, kończy się błędem jak z SQLite: `500 SQLSTATE[23000]: Integrity constraint violation: 19 FOREIGN KEY constraint failed (…delete from "users" where "id" = 9)`. Kaskada idzie na dowolną głębokość (dzieci dziecka też znikają), a klucz z restrict gdziekolwiek w tym drzewie blokuje całe usunięcie, więc nic nie znika do połowy. W przykładzie sesje mają cascade; zadania usuwa razem z kontem `UserController@destroy` (`$user->tasks()->delete()`), a admina restrict nie pozwala usunąć, dopóki ma rolę.
- Migracje frameworka: `users` i `sessions` (tabele 1 i 2), przed migracjami aplikacji.
- Hasła: typ pola 4 to `'hashed'` + `$hidden`. Działają `Hash::make` i `Hash::check` w SAKO.
- Logowanie jak Sanctum: `POST /api/login` daje token `id|sekret`, który potem idzie w `Authorization: Bearer …`. Do tego `GET /api/user`, `POST /api/logout` i zmiana hasła `PUT /api/password` z polami `old`, `new`, `repeat`.
- `$fillable`: kolumna w opisie pola (0 guarded, czyli ignorowane; 1 fillable; 2 tylko przy tworzeniu, potem `The password field is prohibited.`; 3 wyliczane przez `withCount`/`withSum`, też guarded).
- Zadania należą do użytkownika: `user_id` ustawia kontroler z tokenu, a bramka `TOW` (policy) wpuszcza tylko właściciela.
- `created_at` / `updated_at` (typ pola 5): czas podaje operator (`date +%s.%N`), pole trzyma go jako dzień od 1970 i tick 1/64 s (2 słowa, UTC), a SAKO samo liczy z niego datę ISO `2026-12-06T18:01:01.125000Z` (algorytm dni → data). Tick to 15 625 µs, więc sześć miejsc po przecinku z Laravela jest dokładnych. PATCH, który niczego nie zmienia (każde przysłane pole równe zapisanemu albo żadnego pola fillable), niczego nie zapisuje i nie rusza `updated_at`, jak `save()` bez zmienionych atrybutów; pole, które się zmieniło, ma bit „zmienione” w swoim słowie statusu (jak `wasChanged`).
- Reguły `unique` (np. email, `The email has already been taken.`) i zakres liczb całkowitych (`must be between …`).
- Zapytanie z adresu jak `spatie/laravel-query-builder` i `->paginate()`: `GET /api/users?filter[name]=ł&sort=-createdAt&page=2&perPage=10` zwraca `{"data":[…],"meta":{"currentPage":2,…,"total":40}}`. Klucze API są w camelCase (`createdAt`, `todoMinutes`, `isAdmin`, `meta.currentPage`): model trzyma nazwy kolumn w snake_case, a `_x` wychodzi jako `X`, natomiast klucze żądania, `sort` i `filter[…]` przyjmują camelCase albo snake_case, jak middleware zamieniające wejście na snake_case. Komunikaty walidacji mają brzmienie z Laravela (`The due on field…`). W odróżnieniu od paginatora Laravela nie ma sekcji `links`: jej adresy GET nie niosłyby filtrów z treści QUERY (ani, bez `withQueryString()`, filtrów z adresu), a `meta` ma wszystko, czego klient potrzebuje do stron. Filtr tekstu działa jak „zawiera”, bez wielkości liter, także dla polskich liter; kilka filtrów naraz to AND.
- Nowa metoda HTTP `QUERY` (GET z treścią): `curl -X QUERY localhost:7683/api/users -d '{"filter":{"name":"ł"},"sort":"-tasksCount","page":1}'` robi to samo, co parametry w adresie (`filter[name]=ł&…` w treści też działa). Framework zamienia JSON na napis zapytania obok bajtów żądania, więc query builder czyta jedno i drugie tak samo. Front pobiera tak listę użytkowników.
- Limit żądań na wybranych trasach: `( )=APT(GET, TSK(), TIX(), TOW(), 60)` to `->middleware('throttle:60,1')`, czyli 60 na minutę na zalogowanego użytkownika (gościa na adres IP), po auth, a przed route model binding. Nagłówki `X-RateLimit-Limit` / `X-RateLimit-Remaining`, potem `429 {"message":"Too Many Attempts."}` z `Retry-After`. `route:list` pokazuje `throttle:60,1`.
- Logowanie jak w Breeze: 5 złych haseł na minutę na konto, na które ktoś się loguje, potem `422 Too many login attempts. Please try again in 59 seconds.` (także przy dobrym haśle); udane logowanie czyści licznik. Limiter nie zabiera trwającego okna innemu kluczowi, więc blokady nie da się wymazać zgadywaniem na innych kontach. Gdy trwają wszystkie 32 okna, logowanie jest zamknięte na minutę także przy dobrym haśle, zamiast zostać bez limitu. Nieznany e-mail dostaje ten sam `Hash::check` co prawdziwy, więc czas odpowiedzi nie zdradza, które konta istnieją.
- Po każdym żądaniu z bębna znika to, co przysłał klient: bajty żądania (z tokenem i treścią), obiekt z żądania i jawne hasło do `Hash::make`, a także dwie liczby losowe od operatora, które po logowaniu są sekretem nowego tokenu.
- `GET /` to strona powitalna (z licznikiem żądań i zajętością bębna), a `GET /up` to health check jak w Laravelu 11. Obie to widoki, jak w Blade: `resources/views/welcome.blade.html`, `up.blade.html` i `head.blade.html` (dołączany przez oba) to HTML z `@props(CNT, USED)`, `{{ CNT }}`, `@if (DN)` … `@endif` i `@include(head)`. `make` kompiluje je programem `sakoblade`, budowanym w SAKO ze źródeł frameworka (`framework/kernel/blade.sako`), do `bootstrap/cache/views.sako`: podprogram na widok (V i dwie pierwsze litery nazwy: `VWE`, `VUP`), HTML jako teksty `K)◊T` z liczbami w `TABLICA`. `framework/views.sako` tylko liczy dane i woła `( )=VWE(CNT, USED, ROWS, DN)`.
- `./sakosan down` / `up` (503 `Service Unavailable` dla wszystkich żądań) i `./sakosan about`.
- Log na taśmie magnetycznej H: każde żądanie to blok TM z 27 słów (ścieżka po 3 bajty w słowie), rotowany jak kanał `daily`: bieżący log to jedna szpula na taśmie H, do 1000 wpisów (około 86 KB z około 10 mln znaków szpuli), więc żądanie nie zmienia szpul; pełna idzie blok po bloku na następną z 9 szpul archiwum na taśmie G (w kółko, ostatnia na bębnie 98), a taśma H zaczyna się od nowa. Bez bufora na cały zbiór: rozdział musi się zmieścić w pamięci ZAM-41, a `./sakosan pail [N]` wypisuje ostatnie N wpisów (domyślnie 20, z kilku szpul) w formacie `laravel.log` (`[2026-12-06 20:43:52] local.WARNING: GET /api/nope 404 {"user_id":8}`). Bez śledzenia na żywo: działający program trzyma blokadę taśmy i bębna.
- Prawdziwa tabela `migrations` (tabela 20), jak w Laravelu, tylko z `created_at` / `updated_at`. Migracja nie zna swojej nazwy, więc kluczem są dwie liczby z nazwy pliku: `2026_12_06_151934_…` → data `261206`, godzina `151934`. `make build` (`framework/cgi/migrations.awk`) owija każdy plik migracji w migrator: `( )=MGB(261206, 151934, M02())`, kod migracji, `( )=MGE(…)`. Migracją może więc być dowolny kod SAKO, nie tylko `Schema::create`.
- Zmiana typu kolumny (`->change()`) to migracja, która mówi oba typy: `( )=CHANGE_COLUMN(TASK(), TASK_DESCRIPTION, TYPE_BYTES, TYPE_TEXT)` w `2026_12_07_120000_change_description_to_text` zmienia `tasks.description` z `BAJTY` na `TEKST`, żeby opisy mogły mieć polskie litery i emoji. Model ma już nowy typ; migracja najpierw sprawdza wszystkie wiersze (długość, znaki 0–255, gdy celem są `BAJTY`) oraz liczy wiersze bębna potrzebne na nowe wiersze, i przepisuje je dopiero, gdy wszystkie pasują i wolnych wierszy starcza. Inaczej kończy się `FAIL` z `Column change failed on row id 1: character 322 does not fit BAJTY (0-255). Nothing was changed.` (albo `the new rows need 3 more drum rows, only 0 are free`), zostaje oczekująca, a `migrate` się na niej zatrzymuje. Pozostałe pola tekstowe idą z prawdziwą długością, więc przepisanie nie zajmuje wierszy na puste miejsce. Zmiana na ten sam typ nic nie robi. Na czas przepisywania bęben 312 trzyma numer tabeli: sako.rs zapisuje bęben także po błędzie wykonania, więc przerwane przepisywanie zostawia znacznik, a każdy następny `migrate` odmawia (`A column change was interrupted, so a table is half converted.`), dopóki bęben nie wróci z kopii albo nie pójdzie `migrate:fresh`.
- Zmiany schematu, które przesuwają pola w wierszu (typ liczby, nowe, usunięte albo przestawione kolumny), idą przez `CONVERT_TABLE`. Migracja mówi, jak tabela wygląda przed i po: zrzuty modelu w `database/schema`, jak zrzut schematu w Laravelu (`TASK_2026_12_07`: `hours` ułamkowe, `done` całkowite; `TASK_2026_12_08`: `minutes`, bool), więc stara migracja nie zależy od tego, jak model wygląda dziś. Pola parują się po nazwie w API, więc kolumny można dodawać, usuwać i przestawiać: nowa kolumna dostaje wartość domyślną z modelu (`DEFF`, `DEF`), a bez niej jest null, gdy jest nullable, a inaczej zerem swojego typu (jak domyślne wartości MySQL), usunięta traci dane, a katalog kluczy obcych dostaje nowe numery pól. Zmiana nazwy jest jawna, jak `renameColumn`: `( )=CONVERT_TABLE(TASK_2026_12_07(), TASK_2026_12_08(), TASK_MINUTES, OLD_TASK_HOURS, MINUTES_PER_HOUR)` w `2026_12_08_110000_tasks_hours_to_minutes_done_to_bool` robi nowe pole `minutes` ze starego pola 3 (`hours`) razy 60, zaokrąglone połówkami od zera, i w tym samym przebiegu zamienia `done` na bool. Liczba ↔ liczba (całkowite, ułamkowe, bool, decimal) przechodzi przez wartość; każde inne pole musi zachować typ i może tylko urosnąć. `( )=FILL_COLUMN(MODEL(), J, X)` to `UPDATE … SET kolumna = X` dla kolumny liczbowej, boola albo daty (data jako dzień od 1970), dla wartości, których nie daje wartość domyślna modelu. Co zrobić, mówi mapa pozycji na bębnie: mapa starego układu to konwersja, mapa nowego to „już zrobione”, każda inna przy pustej tabeli to tabela założona przez nowszy model (nowy bęben), a przy tabeli z wierszami to błąd. Jak w `CHANGE_COLUMN` najpierw liczone są potrzebne wiersze i każda wartość musi się zmieścić w nowym typie (`Column change failed on row id 2: the value does not fit the new column. Nothing was changed.`), przepisywanie idzie pod znacznikiem 312, a każdy błąd kończy się `FAIL` i niczego nie zmienia. `CHANGE_COLUMN` też nic nie robi na tabeli bez wierszy.
- `./sakosan migrate` jak w Laravelu: przy pierwszym uruchomieniu `INFO  Preparing database.` / `Creating migration table`, potem `INFO  Nothing to migrate.` albo tylko oczekujące migracje z `DONE`, w nowym batchu (ostatni batch w tabeli + 1, więc nieudany migrate nie zjada numeru); `migrate:status` z `Ran at / Batch / Status` (`2026-12-07 00:41:36 [1] Ran`, `Pending`) albo `Migration table not found.`, niczego nie zakładając; `migrate:fresh` usuwa wszystkie tabele i wykonuje wszystko od nowa.
- Zanim `migrate` cokolwiek zmieni (i przed `migrate:fresh`), SAKO zapisuje cały bęben na taśmę magnetyczną B: `INFO  Drum backed up to tape B, reel 3.` Taśma B ma 10 szpul w pierścieniu, na każdej jedną kopię, więc zostaje ostatnie 10 (blok nagłówka z rozmiarem bębna, czasem i powodem, potem bęben w blokach po 1024 słowa). `./sakosan database:restore` przywraca ostatnią (`database:restore 3`: trzecią od końca, najwyżej 9): `INFO  Drum restored from tape B, reel 2: the backup before migrate at 2026-12-10 18:14:07.` Najpierw czyta całą kopię (niepełna zostawia bęben bez zmian), potem zapisuje obecny bęben na następną szpulę, dlatego kopii 10 nie da się przywrócić, i dopiero wtedy zapisuje bęben, więc `database:restore 1` cofa przywrócenie. Licznik żądań, przerwa techniczna i szpula archiwum logu zostają bez zmian. Operator nie kopiuje już pliku bębna; starsze kopie z tego czasu zostają w `database/backups`.
- `./sakosan database:resize` po zmianie rozmiaru bębna (w kodzie i w `sako.ini`): wiersze zachowują numery i miejsca, w puli przybywa albo ubywa wierszy, a bufor przechodzi na nowy koniec (wyzerowany), po kopii na taśmie B. Do tego czasu żądania HTTP dostają 503, a `migrate` odmawia. Mniejsza pula jest dozwolona tylko wtedy, gdy mieszczą się w niej wszystkie zajęte wiersze, o co dba `database:compact`.
- `./sakosan database:compact` przesuwa zajęte wiersze na początek puli, po kopii na taśmie B, i mówi, jak dużego bębna potrzebują: `INFO  Drum compacted: 136 of 1428 rows in use, now at the start of the row pool.` oraz `The drum needs DRUM_WORDS of at least 4096 + 43 x 704 = 34368 words (the rows in use, but no fewer than 704: the buffer behind the pool holds the request bytes).` Pula nie schodzi poniżej 704 wierszy: bufor za nią, 2 słowa na wiersz, trzyma też bajty żądania (4096 bajtów, z zerowaniem po żądaniu 1408 słów), więc bęben mniejszy niż 34368 słów nie ma na nie miejsca (`make build` odmawia mniejszego `DRUM_WORDS`). Wiersze przechodzą w całości i zachowują kolejność, a zmieniają się tylko dowiązania między wierszami jednego obiektu: id, klucze obce i tokeny wskazują id, nie wiersze, więc nic poza tym. Słowo bębna 3587 zaznacza, dokąd sięgają wiersze (n + 1: zajęte mogą być tylko wiersze 0 … n−1; 0: jeszcze nie wiadomo, policzy je następne żądanie albo komenda). Każdy nowy wiersz je podnosi, usunięcie zostawia bez zmian, `compact` ustawia dokładnie. Wersja, której pula kończy się poniżej tego znacznika (z mniejszym rozmiarem bębna), odpowiada na każde żądanie HTTP 503 (`The drum has rows where this build keeps its request buffer`) i odmawia każdej komendy, zanim bajty żądania trafią do jej bufora, który leżałby na tych wierszach.
- Zmniejszanie bębna: (1) `./sakosan database:compact` obecną wersją; (2) mniejszy rozmiar bębna w kodzie, nie mniejszy niż wypisany (plus zapas), i budowanie; (3) `./sakosan database:resize`; (4) opcjonalnie mniejsze `beben` w `sako.ini`. sako.rs czyta i zapisuje wtedy tylko tyle słów pliku bębna, a reszta pliku zostaje bez zmian: skraca go `truncate -s $((3 * N)) database/beben.bin`. Pod `sako -b R:…` plik bębna nie może być większy niż obszar danych, więc trzeba go skrócić najpierw.
- `sakosan` to sam operator: buduje `./application` i podaje mu `CMD`, liczby losowe, czas i bajty polecenia. Wszystkie komendy (frameworka i aplikacji) zgłaszają się w SAKO przez `( )=CMD(SYGNATURA(), OBSŁUGA())`: dopasowanie nazwy i skrótu jak w artisanie (`abo` → `about`, `mak:mod` → `make:model`, `mi:` → `Did you mean one of these?`), `list` z przestrzeniami nazw, opisy i `Command "x" is not defined.` liczy program SAKO w kilku przebiegach. Operator robi tylko to, czego SAKO nie umie: zapisuje zbiory (`K)◊Z POCZATEK ścieżka` … `K)◊Z KONIEC`; ścieżka jest zapisana jak tekst `K)◊T`, `APP/◊P MODELS/◊P POST.SAKO`) i uruchamia `make test` (`K)◊O TEST`). Oba znaczniki to komentarze SAKO w KW6. Jest też `./sakosan inspire`.
- `./sakosan make:model Post` (`app/Models/Post.sako` z migracją) i `make:migration create_posts_table` (`database/migrations/`): SAKO pisze kod SAKO (model z polami `id`, `name`, `created_at`, `updated_at` i migrację z datą w nazwie), a `sakosan` zapisuje pliki. Nazwy, które nie są poprawną nazwą klasy albo tabeli, są odrzucane, podobnie jak modele, których 3-literowy podprogram jest już zajęty (`Order` → `ORD`, czyli `READ_WORDS` frameworka); listę zajętych nazw składa `make build`. Numer tabeli to pierwszy wolny z 1–19 (20 to `migrations`).
- Testy w SAKO: `make test` (albo `./sakosan test`) dokleja `framework/tests` i `tests/Feature` do `./application-dev` z wbudowanym `sako-dev.ini` (osobny bęben `database/beben-dev.bin` i taśma `storage/logs/laravel-dev.tape`, jak `.env.testing`) i wypisuje wynik jak Pest (`PASS`, `✓`, `Failed asserting that 3 is identical to 4.`, `Tests: 13 passed (42 assertions)`).
- Front bez zależności (`resources/`, kopiowane do `public/build` i podawane pod `/app`, po angielsku): każdy ekran ma swój adres (`/app?done=0`, `/app/users?sort=-tasksCount&page=2`, `/app/users/5`), działają wstecz i dalej, a logo prowadzi na stronę powitalną `/`. Logowanie i rejestracja, moje zadania ze statystykami, filtrami, edycją i opisem, zmiana hasła, ekran przerwy technicznej. Admin dostaje listę użytkowników (sortowanie po kolumnach, też po liczbie zadań, zadania do zrobienia i ich czas, filtry w nagłówkach, strony) i stronę użytkownika w układzie profilu z Jetstreamu: profil, rola admina, nowe hasło bez starego (tylko admin) i usunięcie konta. Formularze nie mają walidacji przeglądarki: błędy 422 przychodzą z SAKO i pokazują się przy polach.
- Relacje: `hasMany`, `hasOne`, `belongsTo` i eager loading do JSON (`GET /api/user` zwraca użytkownika z `"tasks":[...]`).
- Wspólna pula wierszy na bębnie (1428 × 41 słów na bębnie 64k) dla wszystkich tabel. Długie obiekty dokładają wiersze-kontynuacje, kiedy się nie mieszczą: `description` ma 400 znaków. Usunięty obiekt zwalnia wiersze, a id dalej rośnie (autoincrement). Zwolnione wiersze są zerowane, więc e-mail i hash hasła usuniętego użytkownika nie zostają w pliku bębna; skrócony tekst też nie zostawia za sobą ogona starej wartości i oddaje zbędne kontynuacje. Zapytania i `hasMany` zwracają wszystkie pasujące obiekty (najwyżej całą pulę); strona ma do 100.
- Dwa typy tekstu. `TEKST` (typ 3) to tekst w dowolnym Unicode: w obrazie obiektu znak na 24-bitowe słowo (21 bitów mieści cały Unicode, z emoji), na bębnie UTF-8, więc pole mieści dokładnie N znaków, nigdy nie zawodzi na nietypowych znakach, a znak ASCII zajmuje trzecią część słowa. `BAJTY` (typ 6) trzyma znaki 0–255: na e-maile, kody i tokeny (`users.email`); inny znak to 422 z komunikatem reguły `ascii` Laravela (`… must only contain single-byte alphanumeric characters and symbols.`). Oba są binary-safe, łącznie z `\u0000` (JSON wypisuje go z powrotem jako `\u0000`): na bębnie bajty idą po trzy w słowie, słowo 24-bitowe to znak i 23 bity, więc `128 0 0` i `0 0 0` dałyby to samo słowo 0 (bęben trzyma −0 jako +0), a po słowie zerowym następny bajt mówi, które to było (1 albo 2). Zwykły tekst nie ma słów zerowych, więc nic go to nie kosztuje. Kodek bajtów (`PUT_BYTES`, `NEXT_BYTE`, `NEXT_CHAR`) i przepakowanie UTF-8 ↔ UTF-24 są w `framework/text.sako`; log pakuje ścieżkę starszym `PACK_BYTES`.
- Napisy w JSON przyjmują cały Unicode: 4-bajtowe UTF-8 i `\uXXXX`, z parami zastępczymi (`\ud83d\ude80` → 🚀); surogat bez pary staje się U+FFFD, jak w `TextDecoder` przeglądarki.
- Komendy aplikacji (`routes/console.sako`, jak `routes/console.php`): `./sakosan app:users`, `./sakosan app:admin <id> [--revoke]`.
- Pełny UTF-8 w napisach (do U+FFFF), mimo że KW6 zna tylko wielkie litery: SAKO dostaje bajty jako liczby i oddaje znaki jako liczby.
- Brak tabeli: `500 SQLSTATE[HY000]: General error: 1 no such table: tasks`.

## Hash::make w SAKO

SAKO-41-crypt to ARX (dodawanie, obrót, XOR) na słowach 24-bitowych, zbudowany z wyrażeń logicznych ZAM-41 (G 140–151): `A [ X◊Y` (AND), `X+Y` (OR), `-X` (NOT), `X*8` (obrót cykliczny). XOR to `R [ X◊(-Y) + (-X)◊Y`. Dodawanie mod 2²⁴ idzie połówkami po 12 bitów, bo arytmetyka całkowita ZAM-41 kończy się na ±8388607.

Jak w bcrypcie, jest sól i koszt: 2^koszt przebiegów przez hasło i sól. Koszt 10 to około 0,2 s na żądanie. Sól to dwie liczby z `/dev/urandom` od operatora (`index.cgi`). Na bębnie hash hasła to 19 bajtów w strumieniu bajtów wiersza: koszt (1 bajt), dwa słowa soli (po 3 bajty) i 4 słowa skrótu (12 bajtów, 96 bitów); w obrazie obiektu to 7 słów. Nie jest to kryptografia z dowodem, za to jest z 1962 i ma sól.

```bash
curl -X POST localhost:7683/api/users -d '{"name":"Ada","email":"ada@zam41.pl","password":"bęben1962"}'
# {"data":{"id":1,"name":"Ada","email":"ada@zam41.pl",...}}          (bez password)
curl -X POST localhost:7683/api/login -d '{"email":"ada@zam41.pl","password":"bęben1962"}'
# 201 {"data":{"id":1,"userId":1},"token":"1|2853498-2954068"}
# 422 {"message":"These credentials do not match our records.", ...}  przy złym haśle
curl -X PUT localhost:7683/api/password -H 'Authorization: Bearer 1|2853498-2954068' \
     -d '{"old":"bęben1962","new":"taśma1962","repeat":"taśma1962"}'
# 200 {"message":"Password updated."}
# 422 The password is incorrect. / The new field confirmation does not match.
```

Token to `<id sesji>|<sekret>`, a sekret to dwie liczby z kostki operatora. W tabeli `sessions` leży tylko hash sekretu (typ 4, koszt 1, jak SHA-256 w Sanctum). Operator przekazuje nagłówek `Authorization` drugim wierszem strumienia, a Apache ma `CGIPassAuth On`.

## Jak to działa

```
przeglądarka ─► Apache ─► public/.htaccess (/, /up, /api/*) ─► public/index.cgi ─► ./application ─► bęben, taśma H
                                                                sh + od + awk        sako -z
```

**Operator** (`public/index.cgi`, tymczasowo sh + od + awk) zamienia `METODA URI\nAUTHORIZATION\nTREŚĆ` na liczby dla `CZYTAJ : *B`, a w odpowiedzi tokeny `[ 322` na znaki UTF-8. Dokłada dwie liczby losowe, czas (`date +%s.%N`) i skrót adresu IP dla rate limitera. Kiedyś zrobi to `mod_sed` w Apache.

**Budowanie** (`make build`): program jest podzielony na rozdziały (`ROZDZIAL`), bo pod kompilatorem ZAM-41 (`sako -k`) każdy rozdział musi się zmieścić w pamięci ze swoim kodem, zmiennymi i blokami (32 768 słów), a rozdziały nie dzielą podprogramów [G 211–212]. Dane przechodzą między rozdziałami przez bęben. `framework/cgi/chapters.awk` daje każdemu rozdziałowi dokładnie te podprogramy, do których sięga. Generatory budowania przechodzą z awk do SAKO: `sakobuild` (`framework/kernel/build.sako`) pisze już zajęte nazwy podprogramów dla `make:model`, wywołania przejścia modeli na v3 i ich mapy pól (`MAPS_MATCH`) oraz rozdziały testów; czyta pliki jako liczby jak `sakostan`, a to, co wygeneruje, oddaje jako zbiory `K)◊Z`, które `framework/cgi/zbiory.awk` zapisuje w `bootstrap/cache`. Budowanie pracuje tylko wtedy, gdy zmieniło się jakieś źródło (`sakosan` woła je przed każdą komendą), a nowy plik zastępuje stary przez zmianę nazwy, więc trwające żądanie zostaje przy starym. Wynik to `./application`, samodzielny plik z `sako -z -k`: kod maszynowy ZAM-41 z kompilatora sako.rs, wykonywany na jego emulatorze, z wbudowanym `sako.ini` (bęben `database/beben.bin`, taśmy H i G w `storage/logs`). Niczego nie parsuje przy starcie, więc żądanie trwa około 25 ms zamiast 70 ms z interpreterem. `make build SAKO_FLAGS=` buduje wersję interpretowaną (także gdyby kiedyś któryś rozdział przestał się mieścić w pamięci: kompilator odmawia wtedy błędem 99 z rozmiarem każdego rozdziału). `make test` buduje `./application-dev` z testami jako rozdziałami, skompilowane tak samo.

```
0   framework/kernel/0-entry.sako    polecenie operatora (HTTP, CMD, TEST), żądanie na bęben,
                                     zaślepki tras ( )=RTS(...) wybierają rozdział trasy (bęben 99);
                                     404, 405, 413, 503, /, /up
1   framework/kernel/1-console.sako  sakosan: komendy ( )=CMD(...), routes/console.sako, route:list
2   framework/kernel/2-migrate.sako  migrate, migrate:fresh, migrate:status + database/migrations/*
10+ routes/api.sako                  rozdział na grupę "K)◊CHAPTER": ( )=APP(GET, TSK(), IDX()) ...
                                     (szablon framework/kernel/3-http.sako)
60+ testy                            ./application-dev: rozdział na plik testów
    (każdy rozdział)                 + podprogramy, do których sięga, z framework/ i app/
KONIEC
```

**Model** to funkcja `TSK(K)`, której framework pyta o opis (przekazywana przez nazwę, `TSK()`):

| K | znaczenie |
|---|---|
| 0, 1 | liczba pól, numer tabeli na bębnie |
| 3 | klucz trasy: pole, po którym route model binding szuka obiektu (0 = id), jak `getRouteKeyName()`; `Admin` ma `user_id`, więc `DELETE /api/admins/5` odbiera rolę użytkownikowi 5 |
| 10, 11… | długość i litery (ASCII) nazwy w API |
| 100(J+1) | typ pola J: 1 CALKOWITE, 2 ULAMKOWE, 3 TEKST (w obrazie UTF-24, na bębnie UTF-8), 4 HASŁO (hashed, hidden), 5 CZAS (dzień i tick 1/64 s), 6 BAJTY (0–255), 7 BOOL (`true`/`false`, jeden bit w wierszu), 8 DATA (dzień od 1970, w JSON `"2026-12-24"` jak z castem `date:Y-m-d`), 9 DECIMAL (dokładne setne w 2-słowowej liczbie ułamkowej, do ±2 748 779 069,43, w JSON `"12.34"` jak z castem `decimal:2`) |
| +1, +2 | długość tekstu, drugi wymiar (hasło: koszt; czas: 1 przy tworzeniu, 2 też przy zmianie; liczba całkowita: tabela rodzica, czyli klucz obcy, ujemna dla cascade) |
| +3 | reguły, sumowane: 1 wymagane (brak przy POST/PUT, null albo pusty tekst → 422), 2 unique, 4 nullable (`tasks.description`) |
| +4, +5 / +6, +7 | czy min, min / czy max, max (dla tekstu min to długość) |
| +8 | fillable: 0 guarded (ignorowane), 1 tak, 2 tylko przy POST (inaczej 422 prohibited), 3 wyliczane (`withCount`/`withSum`; guarded, w JSON dopiero po wyliczeniu) |
| +10, +11… | długość i litery nazwy pola |
| +30, +31 | czy jest wartość domyślna, wartość domyślna (`DEFF=1 DEF=3`): liczba, bool (0/1), decimal w jednostkach albo data jako dzień od 1970. Dostaje ją pole, którego nie ma przy tworzeniu, i kolumna dodana przez `CONVERT_TABLE` w istniejących wierszach, jak `->default(3)` |

Dane opisu siedzą w `TABLICA`, gdzie wszystko od litery do `=` lub `:` jest komentarzem (G 73), więc schemat wygląda tak:

```
TABLICA (3, 23) : P
TITLE: TYP=3 DL=32 W=0 REQ=1 MINF=0 MIN=0 MAXF=0 MAX=0 FILL=1 DEFF=0 DEF=0
       NAZWA=5 T=116 I=105 T=116 L=108 E=101 0 0 0 0 0 0 0
MINUTES: TYP=1 DL=0 W=0 REQ=0 MINF=1 MIN=0 MAXF=1 MAX=1440 FILL=1 DEFF=0 DEF=0
       NAZWA=7 M=109 I=105 N=110 U=117 T=116 E=101 S=115 0 0 0 0 0
```

**Trasy** (`routes/api.sako`): jedna linia na endpoint, `( )=APP(METODA, MODEL(), KONTROLER(), BRAMKA())`. Pierwsza pasująca wygrywa. `( )=` to wywołanie formuły operacyjnej z pustą listą wyników, czyli procedura bez wartości (`(A,B)=F(X)` zwraca dwie). Kolejność jak w Laravelu: trasa, gość bez dostępu (401), `throttle` na trasach `APT` (429), route model binding (404), bramka (401/403), walidacja (400/422), kontroler.

```
CALKOWITE : TSK(), LGN(), LGO(), CUR(), PWD(), PUB(), ATH(), SLF(), TOW()
( )=APP(POST,   LGN(), LOG(), PUB())     K) /api/login
( )=APP(POST,   LGO(), OUT(), ATH())     K) /api/logout
( )=APT(GET,    CUR(), UWT(), ATH(), 60) K) /api/user, throttle:60,1
( )=APP(PUT,    PWD(), PWC(), ATH())     K) /api/password
( )=APP(POST,   USR(), STO(), PUB())     K) rejestracja; domyślne: IDX, STO, UPD, DST
( )=APP(PATCH,  USR(), UUP(), UPL())     K) swoje konto albo admin (UserPolicy)
( )=APT(GET,    TSK(), TIX(), TOW(), 60) K) moje zadania (query builder)
( )=APT(POST,   TSK(), TST(), ATH(), 60) K) user_id z tokenu
```

**Bramka** to funkcja `G(A)` → 1 albo 0, gdzie `A` to adres obiektu z route model binding. Zalogowany użytkownik leży na bębnie pod adresem 5 (0 = gość). Własną bramkę pisze się tak samo jak `SLF` w `framework/gates.sako`.

**Model bez tabeli** (`TABELA=0`, jak FormRequest) tylko parsuje i waliduje treść. Tak działają `LGN` (`/api/login`) i `PWD` (`/api/password`). Zapis do bazy to decyzja kontrolera, a nie modelu.

**Query builder** (`framework/query.sako`), np. w `TIX`:

```
( )=DBQ(M())              K) Task::query()
( )=DBW(3, 3, 60.)        K) ->where('minutes', '<=', 60) OP: 1 = 2 < 3 <= 4 > 5 >= 6 <>
( )=DBO(2, 1)             K) ->orderBy('done')            1 rosnąco, 2 malejąco
(*L, N) = DBG(0, 1428)    K) ->get(): adresy obiektów na bębnie (najwyżej cała pula)
```

Modelu nie da się zapisać jako liczby, więc `DBQ` zapisuje na bębnie numer tabeli i układ pól. Dalsze kroki potrzebują już tylko liczb. Tekst jest porównywany po pierwszych 3 znakach w polskiej kolejności alfabetu, bez wielkości liter (A, Ł, Z, jak `utf8mb4_polish_ci`), a sortowanie jest stabilne. Bool porównuje się jako 0 albo 1, czas w tickach od 1970, data jako jej dzień od 1970, a decimal w setnych, więc warunek na decimalu pisany w kodzie bierze setne (`->where('price', '<=', 12.5)` to `1250.`); `?filter[price]=12.5` i `?filter[due_on]=2026-12-24` przeliczają same.

**Relacje** to, jak w Laravelu, zwykłe zapytania (`framework/query.sako`):

```
(*L, N) = HMN(TSK(), 4, ID)        K) $user->tasks: tasks.user_id (pole 4) = id
(A) = HON(TSK(), 4, ID)            K) hasOne: pierwszy albo 0
(B) = BLT(TSK(), A, 4, USR())      K) $task->user: adres użytkownika albo 0
( )=JHM(USR(), BA, TSK(), 4)       K) {"id":1,...,"tasks":[...]}  (load('tasks'))
```

**Komendy aplikacji** (`routes/console.sako`, odpowiednik `routes/console.php`): `( )=CMD(SYGNATURA(), OBSŁUGA())`. Sygnatura to model bez tabeli, którego nazwa jest nazwą komendy (`app:users`), a `ARG(K)` daje K-ty argument jako liczbę. `( )=H(1)` wypisuje opis, `( )=H(0)` wykonuje komendę:

```
$ ./sakosan app:admin 1
  INFO  Ada <ada@zam41.pl> is now an admin.
$ ./sakosan app:users
       1  Ada <ada@zam41.pl>  admin
       2  Jan <jan@zam41.pl>
$ ./sakosan app:nic
  ERROR  Command "app:nic" is not defined.
```

Bycie adminem to sprawa aplikacji, nie frameworka: przykład ma tabelę `admins`, bramkę `ISA` (`GET /api/users` tylko dla admina) i flagę `isAdmin` w `GET /api/user` i na liście użytkowników. Rolę nadaje `POST /api/admins {"userId":5}`, a odbiera `DELETE /api/admins/5` (kluczem trasy adminów jest `user_id`).

**Kontroler** dostaje `( )=C(MODEL(), A, R)`: `A` to adres na bębnie obiektu z `/{id}` (0 bez id), `R` to adres obiektu zbudowanego z treści żądania. Zmiennych globalnych w SAKO nie ma, więc wspólny jest tylko bęben.

**Bęben** (64k słów, `database/beben.bin`):

| adres | zawartość |
|---|---|
| 1 | licznik żądań |
| 2, 3 | sól i sekret tokenu z bieżącego żądania (2 × 24 bity z `/dev/urandom`, ze znakiem; sekret w tokenie to ich moduł, więc w `id\|a-b` nie ma minusa); zerowane po żądaniu i po komendzie |
| 4 | zabrakło wierszy przy zapisie (507) |
| 9 | przerwa techniczna (`sakosan down`) |
| 15–19 | limit żądań (zostało, limit, `Retry-After`), status odpowiedzi do logu, czy metoda QUERY |
| 84, 86 | `?zapytanie`: początek i koniec w bajtach żądania |
| 88, 90 | czas od operatora (sekundy od 1970 z ułamkiem, liczba ułamkowa; pola trzymają dzień i tick), skrót adresu IP klienta |
| 92–98 | konsola: licznik zgłoszeń komend, dokładna, ile skrótów, ostatni skrót, wybrana, akcja jądra; ostatnia szpula archiwum logu na taśmie G (0: jeszcze żadna) |
| 99 | rozdział trasy żądania (wybiera go rozdział 0 zaślepkami tras) |
| 312 | zmiana kolumny przepisuje tę tabelę (zostaje, gdy przepisywanie przerwano) |
| 313–315 | błąd migracji: znak albo potrzebne wiersze (albo numer tabeli), id wiersza albo wolne wiersze, powód (1–5, 7 i 8 zmiana kolumny, 6 numer tabeli spoza 1–20) |
| 317–320 | migrator: wykonać migrację, tryb, liczba oczekujących, batch tego uruchomienia |
| 5, 6 | zalogowany użytkownik i jego sesja (z tokenu), 0 = gość |
| 10–14 | metoda, obsłużone, id, zasób pasuje (405), tryb |
| 20–61 | nazwa zasobu z URI |
| 80, 82 | początek i koniec treści |
| 100–300 | ścieżka |
| 1536–1855 | stan query buildera: tabela, warunki (do 8), układ pól (do 40), teksty do filtrów (do 4) |
| 1856–1983 | rate limiter: 32 klucze (użytkownik, IP gościa, 5000000+id dla prób logowania), licznik, początek okna |
| 2048–2761 | eager loading: `hasOne` dla każdego wiersza puli, dwa 12-bitowe wpisy w słowie (numer wiersza dziecka + 1) |
| 1104–1523 | format wiersza v3: mapa każdej tabeli (21 słów, pisze ją `migrate`): wersja i to, gdzie w wierszach leży każde pole, z rodzajem (wartość, bool, indeks) |
| 2944–3455 | drugi obraz obiektu (zmiana obiektu, sesje, migracje) |
| 3456–3519 | słowo statusu każdego pola drugiego obrazu obiektu (2: null, 4: zmienione przez update) |
| 3520–3583 | pola wyliczane w tym żądaniu (`withCount`/`withSum`): słowo J to tabela, której pole J wyliczono |
| 3584, 3585 | geometria puli, zapisuje ją `migrate`: rozmiar bębna i liczba wierszy (inna niż stałe w kodzie: 503 i `migrate` odmawia, jak przy starych wierszach) |
| 3586 | ostatnia szpula z kopią bębna na taśmie B, + 1 (0 = jeszcze żadnej) |
| 3587 | dokąd sięgają wiersze: n + 1, gdy zajęte mogą być tylko wiersze 0 … n−1 puli (0 = jeszcze nie wiadomo); podnosi go każdy nowy wiersz, dokładnie ustawia `database:compact` |
| 2762–2943, 3588–3839 | wolne (zapas na rozwój aplikacji) |
| 3840–4007 | klucze obce tabel (odświeżane przy każdym `migrate`) |
| 4008–4095 | liczniki testów (tylko `./application-dev`) |
| 400–463 | słowo statusu każdego pola obiektu z żądania: 1 przysłane, 2 null, 4 × (błąd walidacji − 4220) |
| 512–1023 | obiekt z żądania, obraz obiektu; zerowany po żądaniu |
| 1024–1088 | jawne hasło dla `Hash::make` po walidacji (długość i do 64 znaków); zerowane po żądaniu |
| 1984–2047 | konsola: bieżąca przestrzeń nazw przy liście komend |
| 7, 8 | zawsze 0 (odczyt pola z wiersza, którego jeszcze nie ma) |
| 340+T, 360+T | tabela T istnieje, następne id tabeli T (1 users, 2 sessions, 3+ aplikacja, 20 migrations) |
| 4096–62643 | pula 1428 wierszy po 41 słów, wspólna dla wszystkich tabel (na bębnie 64k; pula i bufor wynikają z rozmiaru bębna, co do którego kod i `sako.ini` muszą się zgadzać) |
| 62644–65535 | bufor, 2 słowa na wiersz puli, używany tylko w trakcie żądania: bajty żądania po trzy w słowie (zerowane po żądaniu), dwie tablice sortowania zapytania, znaczniki usuwania, lista `hasMany`, dowiązania wierszy w trakcie `database:compact` |

Obraz obiektu (obiekt z żądania pod 512, drugi pod 2944) ma stałe przesunięcia: `[tabela, (nieużywane), pole 0 (id), pole 1, …]`, a to, co znaczy wartość pola (przysłane, null), mówią słowa statusu obrazu (słowo na pole zamiast masek 2^J, które kończyły się na 23 polach; model może mieć teraz do 40 pól, tyle mieści układ pól query buildera); CALKOWITE 1 słowo, ULAMKOWE 2, CZAS 2 (dzień, tick), BOOL 1 (0 albo 1), DATA 1, DECIMAL 2 (setne), hash hasła 7, TEKST 1 + długość (znak na słowo), BAJTY 1 + długość (bajt na słowo). W puli obiekt to wiersz v3: z obrazu pakuje go `PACK_OBJECT`, a rozpakowuje `UNPACK_OBJECT`. Zaczyna się od części stałej pod stałymi przesunięciami: id, liczby NOT NULL (najpierw 2-słowowe), boole po dwa bity, jedenaście w słowie (`00` null, `10` false, `11` true), potem indeks każdego innego pola i indeks końca. Indeks to adres bajtu (3 × słowo + bajt), więc długość pola to następny indeks minus jego własny, a długość 0 to null. Dalej leżą dane tych pól: liczby nullable i jeden strumień bajtów, w którym jedno za drugim idą wszystkie pola tekstu (UTF-8), hashe haseł (19 bajtów) i pola bajtów. Nic nie zajmuje miejsca, którego nie używa: ani pole nullable z wartością null, ani pusty tekst, ani dopełnienie między polami. Część stała musi się zmieścić w pierwszym wierszu (40 słów), co sprawdza `Schema::create`. Jedno pole czyta się bez przechodzenia po modelu (`ROW_FIELD`): to, gdzie leży każde pole każdej tabeli, mówi mapa na bębnie (5200–5619), którą pisze `migrate`, z rodzajem pola (wartość, bool, indeks) i przesunięciem. Bębny ze starszymi wierszami dostają na każde żądanie HTTP 503 z „Run ./sakosan migrate”, dopóki `migrate` ich nie przepisze: wiersze formatu v2 (64 słowa od 8192) przepisuje on na miejscu przed wszystkim innym, obiekt po obiekcie przez obraz do nowej puli, która zaczyna się poniżej starej (`framework/upgrade.sako`, dla każdego modelu z tabelą, listę daje `make`). Tak mieści się do 99 wierszy v2; większy bęben v2, starszy format (najpierw przez laravel.sako `bad3009`) albo inny rozmiar bębna dostają odmowę i nic się nie zmienia.

Wiersz puli ma 41 słów. Słowo 0 to `T·2¹⁸ + numer następnego wiersza` (1–1428, 0 kończy łańcuch) w głowie obiektu tabeli T, to samo z minusem w kontynuacji i 0 w wolnym wierszu; id to słowo 1. Każdy wiersz łańcucha niesie 40 słów obiektu (swoje słowa 1–40), więc przesunięcie L leży w wierszu L/40 łańcucha, w słowie 1 + L mod 40 (`LAD`; `LAW` do zapisu dokłada pierwszy wolny wiersz, gdy łańcuch się kończy). Wiersze przybywają tylko na to, co zapisane: użytkownik zajmuje 1 wiersz, zadanie bez opisu 1, opis na 400 znaków około 4 (ASCII) do 7 (polskie litery).

Dlaczego 41 słów: najliczniejsze obiekty to zadania, a wiersz dobrano pod to, ile ich się zmieści (rozdział 9.13 specyfikacji w katalogu roboczym). W wierszu v3 (UTF-8, bez wpisów katalogu dla pól stałych i booli) użytkownik i większość zadań mieszczą się w jednym wierszu z 41 słów, pula ma 1428 wierszy zamiast 896, a przegląd całej puli trwa 1,59× tyle co dawniej. Długość jest nieparzysta, bo znacznik tabeli i dowiązanie dzielą słowo 0: kontynuacja niesie wtedy parzystą liczbę słów (40), więc liczba 2-słowowa od parzystego przesunięcia nigdy nie przechodzi przez granicę wiersza. 41 to też ukłon w stronę ZAM-41.

```
wiersze (nr, typ, następny): (0, 1, -)                    Ada: cały użytkownik w jednym wierszu (e-mail w bajtach)
                             (3, 3, -)                    zadanie bez opisu
                             (4, 3, 5) (5, -3, 6) … (10, -3, -)   opis 400 znaków
```

## Katalogi

Układ projektu Laravela (laravel/laravel); `framework/` gra rolę `vendor/laravel/framework`.

```
app/
  Console/Commands/   komendy aplikacji: AdminCommand (app:admin), UsersCommand (app:users)
  Http/Controllers/   TaskController, UserController, CurrentUserController
  Models/             Task, Admin (User i Session są we frameworku, framework/models)
  Policies/           TaskPolicy, UserPolicy (bramki)
bootstrap/cache/      sklejony build (build.sako, kernel.sako), w .gitignore
database/
  migrations/         0001_01_01_000000_create_users_table, create_tasks_table, …
  beben.bin           bęben, odpowiednik database.sqlite (beben-dev.bin dla testów, backups/ szpule taśmy B)
framework/            framework: kernel, routing, schema, query, json, http, kontrolery, widoki,
                      log, make, testing, cgi; models/ (users, sessions, sygnatury komend), tests/
public/               DocumentRoot: .htaccess, index.cgi, build/ (resources/ skopiowane przez make build)
resources/            views/*.blade.html: widoki / i /up (sakoblade); views/index.html, js/app.js,
                      css/app.css: front pod /app
routes/               api.sako (routes/api.php), console.sako (routes/console.php)
storage/
  logs/               log: taśma H (laravel.0.tape), archiwum na taśmie G (laravel-archive.0…8.tape), sako.log
  framework/tmp/      pliki tymczasowe operatora
tests/Feature/        TaskTest.sako (testy samego frameworka są w framework/tests)
docker/               Dockerfile (sako.rs z GitHuba + httpd:2.4), apache.conf, entrypoint
sako.ini              konfiguracja maszyny, jak .env, wbudowywana w ./application
sako-dev.ini          maszyna dev/testowa, jak .env.testing, wbudowywana w ./application-dev
sakosan               artisan: operator (make build, bajty polecenia na wejście, pliki, make test)
sakostan.ini          maszyna sakostana (make stan): bez bębna i taśm
Makefile              make up, make sako, make build, make test, make stan
```

## Własna aplikacja

Jak `laravel new`: sklonuj albo zforkuj to repozytorium. Przykładowa aplikacja (zadania z adminami) jest punktem wyjścia, a aktualizacje frameworka przychodzą przez `git pull upstream`.

```bash
git clone https://github.com/mblajek/laravel.sako moja-aplikacja && cd moja-aplikacja
git remote rename origin upstream        # później: git pull upstream master
make up                                  # Apache + sako w kontenerze, http://localhost:7683
./sakosan migrate
./sakosan make:model Post                # app/Models/Post.sako + database/migrations/…_create_posts_table.sako
./sakosan migrate
make build                               # sakosan robi to też przed każdą komendą
make test                                # bez sako tutaj build i testy idą w kontenerze
make sako                                # opcjonalnie: przypięte sako (SAKO_REF w docker/Dockerfile) w bin/sako,
                                         # statyczny plik, więc make i sakosan działają bez kontenera
make stan                                # sakostan: znaki spoza KW6, teksty K)◊T zgodne z liczbami
```

Pola dopisujesz w modelu (`app/Models/Post.sako`), endpointy w `routes/api.sako`: `( )=APP(GET, POS(), IDX(), PUB())`. Żeby zacząć bez przykładu, usuń `app/Models/Task.sako` i `Admin.sako`, kontrolery, polityki i komendy w `app/`, migracje przykładu (zostaw `0001_01_01_000000_create_users_table`), trasy w `routes/api.sako` i `routes/console.sako`, `tests/Feature/TaskTest.sako` i front w `resources/` (zostaw widoki `*.blade.html`), potem `./sakosan migrate:fresh`. Bez przykładu build i testy frameworka dalej przechodzą.

## Język

SAKO rozróżnia podprogramy po pierwszych 3 znakach nazwy, a zmienne po 4. To cecha języka, a nie coś do poprawienia później, stąd `TSK`, `IDX`, `TUP`.

## Ograniczenia (na razie)

- Cała baza to 1428 wierszy (na bębnie 64k). `find` i zapytania przeglądają całą pulę (nie ma indeksów). Obiekt ma najwyżej 512 słów logicznie (tyle mieści obiekt z żądania), a treść żądania 4096 bajtów.
- Zapytanie: do 8 warunków, do 4 filtrów tekstowych po 39 znaków, model do 40 pól (opis tabeli ma 12 znaków nazwy). Klucze obce: do 3 na tabelę, w tabelach 1–20.
- `make:migration` odwołuje się do modelu o nazwie z 3 pierwszych liter (`create_posts_table` → `POS`), bo schemat tabeli opisuje model. Bez takiego podprogramu odmawia (`The model function TAG does not exist`), zamiast zapisać migrację, która by się nie zbudowała; `make:model` pisze model razem z migracją.
- Log trzyma 10 × 1000 wpisów (taśma H i 9 szpul na taśmie G); koniec zbioru trzeba znaleźć, czytając szpulę 0 do końca, bo `POSUN` za koniec taśmy to błąd.
- Liczby ułamkowe w JSON mają 4 miejsca po kropce; brak wykładnika w parserze.
- Jedno żądanie naraz: bęben jest blokowany na czas działania programu.

## Dalej

- Kompilator ZAM-41 (`sako -k`, sako.rs) przyjmuje cały program: rozdziały nakładają się w pamięci [G 215–216], a każdy mieści się w 856–32 768 (najciaśniej użytkownicy, 6 766 słów zapasu). `make test SAKO="sako -k"` przechodzi, a skompilowane `./application` odpowiada na ciąg żądań i komend z wydrukiem i bębnem identycznym jak w interpreterze. Wywołania funkcji formalnych idą przez `MODEL_VALUE` i `GATE_VALUE`, bo każde takie wywołanie kompiluje się w gałąź na każdą funkcję przekazywaną w rozdziale przez nazwę, a program główny nie ma bloków, bo kompilator rezerwuje je w każdym rozdziale. Bloki podprogramów są statyczne i się sumują, więc podprogramy, które nigdy nie działają naraz, dzielą jeden: jeden bufor żądania dla HTTP i konsoli, klucz i wartość w jednym bloku parsera JSON, bajty rozpakowywane od razu do bloku wołającego. Dalej: typowy ZAM-41 zostawiał programowi 856–15 872 (`PAO : 15872`); dziś mieści się tak 5 z 10 rozdziałów (0, migracje i trzy rozdziały testów).
- Wygasanie tokenów.
- Zamiana `od`/`awk` na `mod_sed` w Apache.
- `sakosan route:cache`: kompilator tras SAKO → SAKO.

## Licencja

MIT.
