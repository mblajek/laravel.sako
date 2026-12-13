# Laravel SAKO

*[Polska wersja](README_pl.md)*

A REST framework inspired by Laravel, written in **SAKO** (System Automatycznego KOdowania, Poland 1959–1972, ZAM-41 dialect) and running on the [sako.rs](https://github.com/mblajek/sako.rs) interpreter. The database lives on a magnetic drum, the log on magnetic tape, and the web server is Apache via CGI.

```bash
make up                  # Apache + sako in a container, http://localhost:7683
./sakosan migrate        # tables on the drum
./sakosan route:list
curl -X POST localhost:7683/api/users -d '{"name":"Ada","email":"ada@zam41.pl","password":"bęben1962"}'
curl -X POST localhost:7683/api/login -d '{"email":"ada@zam41.pl","password":"bęben1962"}'
# {"data":{"id":1,"userId":1},"token":"1|10673-2051257"}       (your token will differ)
curl -X POST localhost:7683/api/tasks -H 'Authorization: Bearer 1|10673-2051257' \
     -d '{"title":"Laravel port – ZAM-41","minutes":150}'
```

```json
{"data":{"id":1,"title":"Laravel port – ZAM-41","done":false,"minutes":150,"userId":1,…}}
```

Or open http://localhost:7683/app, create an account and add tasks there.

## What works

**HTTP and routing**
- `GET /api/tasks`, `GET /api/tasks/{id}`, `POST`, `PATCH` (only the fields sent), `PUT`, `DELETE`.
- One line per endpoint, with a gate (`PUB`, `ATH`, `SLF`; in the example also `TOW`, `ISA`, `UPL`) → 401 `Unauthenticated.` / 403 `This action is unauthorized.`
- Route model binding: `/api/tasks/77` → `404 {"message":"No query results for model [App\\Models\\Task] 77"}`. A guest gets 401 before the lookup (`auth` runs before `SubstituteBindings`), so nobody can probe which ids exist.
- 404 and 405 with Laravel's messages (a POST to `/api/tasks/12` is a 405, since store has no `{id}`), `400 Malformed JSON.`
- The new HTTP `QUERY` method (a GET with a body): `curl -X QUERY localhost:7683/api/users -d '{"filter":{"name":"ł"},"sort":"-tasksCount","page":1}'` does the same as URL parameters (`filter[name]=ł&…` in the body works too). The framework flattens the JSON into a query string next to the request bytes, so the query builder reads both the same way. The front end loads the user list this way.
- Rate limiting on chosen routes: `( )=APT(GET, TSK(), TIX(), TOW(), 60)` is `->middleware('throttle:60,1')`, i.e. 60 per minute per signed-in user (per IP for guests), after auth and before route model binding. `X-RateLimit-Limit` / `X-RateLimit-Remaining` headers, then `429 {"message":"Too Many Attempts."}` with `Retry-After`. `route:list` shows `throttle:60,1`.
- Login throttling as in Breeze: 5 wrong passwords per minute per target account, then `422 Too many login attempts. Please try again in 59 seconds.` (even with the right password); a successful login clears the counter. The limiter never evicts a running window, so the lockout cannot be wiped by guessing on other accounts. When all 32 windows are running, login is closed for a minute even with the right password, rather than left unthrottled. An unknown email gets the same `Hash::check` as a real one, so the response time does not tell which accounts exist.
- `GET /` is a welcome page (with the request counter and drum usage), `GET /up` is the Laravel 11 health check. Both are views, as in Blade: `resources/views/welcome.blade.html`, `up.blade.html` and `head.blade.html` (included by both) are HTML with `@props(CNT, USED)`, `{{ CNT }}`, `@if (DN)` … `@endif` and `@include(head)`. `make` compiles them with `sakoblade`, a SAKO program built from the framework's sources (`framework/kernel/blade.sako`), into `bootstrap/cache/views.sako`: a subroutine per view (V + the first two letters of its name: `VWE`, `VUP`), the HTML as `K)◊T` texts with their `TABLICA` numbers. `framework/views.sako` only computes the numbers and calls `( )=VWE(CNT, USED, ROWS, DN)`.
- `./sakosan down` / `up` (503 `Service Unavailable` for every request) and `./sakosan about`.

**Models, validation, database**
- Validation from the model description (type, length, required, nullable, min, max), every field at once, as in Laravel: `422 {"message":"The title field is required. (and 2 more errors)","errors":{"title":["The title field is required."],"done":["The done field must be true or false."],"minutes":["The minutes field must be an integer."]}}`, one message per field (its first failing rule). An empty string is null (`ConvertEmptyStringsToNull`). A nullable column takes null (and is null when missing on create); any other column answers null with `is required.` if it is required, otherwise with its type rule (`must be an integer.`). Null takes no room in any type. A bool accepts `true`, `false`, `1` and `0` (`The done field must be true or false.`). A decimal takes a number or a string with at most 2 places (`The price field must have 0-2 decimal places.`), a date only `"YYYY-MM-DD"` that exists (`The due on field must be a valid date.`).
- `unique` (e.g. email, `The email has already been taken.`, case-insensitive like a `*_ci` collation) and the integer range (`must be between …`).
- `$fillable`: a column in the field description (0 guarded, i.e. ignored; 1 fillable; 2 only on create, then `The password field is prohibited.`; 3 computed by `withCount`/`withSum`, guarded too).
- Foreign keys: the second dimension of an integer field is the parent table. `W=1` is `foreignId()->constrained()->restrictOnDelete()`, `W=-1` is `cascadeOnDelete()`. This also gives the `exists` rule (`The selected user id is invalid.`). Deleting a parent that a restrict key points to fails like SQLite: `500 SQLSTATE[23000]: Integrity constraint violation: 19 FOREIGN KEY constraint failed (…delete from "users" where "id" = 9)`. Cascades go any number of levels deep (a child's own cascade children go too), and a restrict key anywhere in that tree blocks the whole delete, so nothing is deleted halfway. In the example, sessions cascade; `UserController@destroy` deletes the tasks with the user (`$user->tasks()->delete()`), unless something else, such as the admin role, restricts it.
- `created_at` / `updated_at` (field type 5): the operator supplies the time (`date +%s.%N`), a field keeps it as a day since 1970 and a tick of 1/64 s (2 words, UTC), and SAKO computes the ISO date `2026-12-06T18:01:01.125000Z` itself (days → civil date). A tick is 15 625 µs, so Laravel's six decimal places are exact. A PATCH that changes nothing (every sent field equal to the stored one, or no fillable field at all) writes nothing and leaves `updated_at` alone, like `save()` without dirty attributes; a field that did change carries a dirty bit in its status word (like `wasChanged`).
- Query builder `DBQ`/`DBW`/`DBO`/`DBG`, eager loading (`with('admin')` with one drum scan per page) and `withCount('tasks')`, also with a `where`, `withSum` (tasks still to do and their minutes) and `withExists('admin')` (the role, a bool). Their results are computed fields of the model (`FILL=3`, a word each, a bool two bits): before the query runs they are filled in for every row in one pass over the children, so they sort and filter like any field (`?sort=-todoMinutes`, `?sort=-isAdmin&filter[isAdmin]=true`) and need no list in memory. A new computed field changes the row layout, so it comes with a migration (`2026_12_13_120000_add_is_admin_to_users_table`), and until that migration has run every HTTP request gets 503 with `Run ./sakosan migrate`: the field map of a table on the drum (written by `migrate`) differs from the one its model gives (`MAPS_MATCH`, generated by `sakobuild`), and the old rows are never read or written with the new layout. JSON shows them only in a request that computed them, as Laravel has `tasks_count` only after `withCount`.
- Query string like `spatie/laravel-query-builder` plus `->paginate()`: `GET /api/users?filter[name]=ł&sort=-createdAt&page=2&perPage=10` returns `{"data":[…],"meta":{"currentPage":2,…,"total":40}}`. API keys are camelCase (`createdAt`, `todoMinutes`, `isAdmin`, `meta.currentPage`): a model keeps snake_case column names and `_x` turns into `X` on the way out, while request keys, `sort` and `filter[…]` take camelCase or snake_case, like a middleware that snake-cases the input. Validation messages keep Laravel's wording (`The due on field…`). Unlike Laravel's paginator there is no `links` section: its GET addresses would not carry the filters of a QUERY body (nor, without `withQueryString()`, those of the address), and `meta` has everything a client needs to page. Text filters are case-insensitive "contains", Polish letters included; several filters combine with AND.
- Relations: `hasMany`, `hasOne`, `belongsTo` and eager loading into JSON (`GET /api/user` returns the user with `"tasks":[...]`).
- One row pool on the drum (1428 × 41 words on a 64k drum) shared by all tables. Long objects take continuation rows when they do not fit: `description` holds 400 characters. A deleted object frees its rows, and ids keep growing (autoincrement). Freed rows are zeroed, so a deleted user's email and password hash do not stay in the drum file; a text that got shorter leaves no old tail behind it either, and gives its spare continuation rows back. Queries and `hasMany` return every matching object (up to the whole pool); a page holds up to 100.
- Two text types. `TEKST` (type 3) is text of any Unicode: in the object image one code point per 24-bit word (21 bits cover all of Unicode, emoji included), on the drum UTF-8, so a field holds exactly N characters and never fails on exotic characters, and ASCII takes a third of a word per character. `BAJTY` (type 6, bytes) holds characters 0–255, for emails, codes and tokens (`users.email`); anything else is a 422 with the message of Laravel's `ascii` rule (`… must only contain single-byte alphanumeric characters and symbols.`). Both are binary-safe, `\u0000` included (JSON prints it back as `\u0000`): on the drum bytes go three per word, a 24-bit word is a sign and 23 bits, so `128 0 0` and `0 0 0` would both be the word 0 (the drum keeps −0 as +0), and after a zero word the next byte says which one it was (1 or 2). Ordinary text never has a zero word, so it costs nothing there. The byte codec (`PUT_BYTES`, `NEXT_BYTE`, `NEXT_CHAR`) and the UTF-8 ↔ UTF-24 helpers live in `framework/text.sako`; the log packs its path with the older `PACK_BYTES`.
- JSON strings take full Unicode: 4-byte UTF-8 and `\uXXXX` escapes, surrogate pairs (`\ud83d\ude80` → 🚀) included; a lone surrogate becomes U+FFFD, as in a browser's `TextDecoder`.
- Framework migrations: `users` and `sessions` (tables 1 and 2), before the application's migrations.
- A missing table: `500 SQLSTATE[HY000]: General error: 1 no such table: tasks`.
- Full UTF-8 in strings (up to U+FFFF), although KW6 only has upper-case letters: SAKO receives bytes as numbers and returns characters as numbers.

**Auth**
- Passwords: field type 4 is `'hashed'` + `$hidden`. `Hash::make` and `Hash::check` work in SAKO.
- Sanctum-like login: `POST /api/login` returns an `id|secret` token for `Authorization: Bearer …`. Plus `GET /api/user`, `POST /api/logout` and `PUT /api/password` with `old`, `new`, `repeat`.
- Tasks belong to a user: the controller sets `user_id` from the token, and the `TOW` gate (a policy) lets only the owner in.
- Nothing the client sent stays on the drum file: after every request the request bytes (with the token and the body), the parsed request object and the plaintext password for `Hash::make` are zeroed, and so are the operator's two random numbers, which after a login are the new token's secret. The same goes for every `sakosan` command: its bytes, the two numbers and the object images are zeroed when it ends.

**Console (`sakosan`)**
- `sakosan` is just the operator: it builds `./application` and feeds it `CMD`, two random numbers, the time and the command's bytes. Every command (framework and application) registers itself in SAKO with `( )=CMD(SIGNATURE(), HANDLER())`; matching names and artisan-style abbreviations (`abo` → `about`, `mak:mod` → `make:model`, `mi:` → `Did you mean one of these?`), `list` with namespaces, descriptions and `Command "x" is not defined.` are all computed by the SAKO program in several passes. The operator only does what SAKO cannot: it writes files (`K)◊Z POCZATEK path` … `K)◊Z KONIEC`, zbiór being the old word for a file; the path is written like a `K)◊T` text, `APP/◊P MODELS/◊P POST.SAKO`) and runs `make test` (`K)◊O TEST`). Both are SAKO comments in KW6.
- A real `migrations` table (table 20), like Laravel's but with `created_at` / `updated_at`. A migration does not know its own name, so its key is two numbers from the file name: `2026_12_06_151934_…` → date `261206`, time `151934`. `make build` (`framework/cgi/migrations.awk`) wraps every migration file in the migrator: `( )=MGB(261206, 151934, M02())`, the migration's own code, `( )=MGE(…)`. So a migration can be any SAKO code, not just `Schema::create`.
- Column changes (`->change()`) are migrations that say both types: `( )=CHANGE_COLUMN(TASK(), TASK_DESCRIPTION, TYPE_BYTES, TYPE_TEXT)` in `2026_12_07_120000_change_description_to_text` moves `tasks.description` from `BAJTY` to `TEKST`, so descriptions can hold Polish letters and emoji. The model already has the new type; the migration first checks every row (length, characters 0–255 when the target is `BAJTY`) and counts the drum rows the new rows will need, and rewrites rows only if all fit and enough rows are free. Otherwise the migration ends in `FAIL` with `Column change failed on row id 1: character 322 does not fit BAJTY (0-255). Nothing was changed.` (or `the new rows need 3 more drum rows, only 0 are free`), stays pending, and `migrate` stops there. Other text fields are copied with their real length, so the rewrite takes no rows for empty space. A change to the same type does nothing. While the rewrite runs, drum 312 holds the table: sako.rs saves the drum even after a runtime error, so an interrupted rewrite leaves the mark, and every later `migrate` refuses (`A column change was interrupted, so a table is half converted.`) until the drum is restored or `migrate:fresh` runs.
- Schema changes that move fields within the row (a number's type, new, dropped or reordered columns) go through `CONVERT_TABLE`. The migration names the table's layout before and after: snapshots of the model in `database/schema`, like Laravel's schema dump (`TASK_2026_12_07`: `hours` a float, `done` an integer; `TASK_2026_12_08`: `minutes`, a bool), so an old migration does not depend on what the model looks like today. Fields pair up by their API name, so columns can be added, dropped and reordered: a new column gets the model's default (`DEFF`, `DEF`), or else is null when nullable and otherwise the zero of its type (as MySQL's implicit defaults), a dropped one loses its data, and the foreign-key directory gets the new field numbers. A rename is explicit, like `renameColumn`: `( )=CONVERT_TABLE(TASK_2026_12_07(), TASK_2026_12_08(), TASK_MINUTES, OLD_TASK_HOURS, MINUTES_PER_HOUR)` in `2026_12_08_110000_tasks_hours_to_minutes_done_to_bool` makes the new field `minutes` out of the old field 3 (`hours`) times 60, rounded half away from zero, and turns `done` into a bool in the same pass. Number ↔ number (integer, float, bool, decimal) converts by value; any other field must keep its type and may only grow. `( )=FILL_COLUMN(MODEL(), J, X)` is `UPDATE … SET column = X` for a number, bool or date column (a date as its day since 1970), for values the model's default does not give. What to do is decided by the position map on the drum: the old layout's map means convert, the new one's means it is done already, any other map on an empty table means a newer model created the table (a fresh drum), and on a table with rows it is an error. As in `CHANGE_COLUMN`, the rows needed are counted first and every value must fit the new type (`Column change failed on row id 2: the value does not fit the new column. Nothing was changed.`), the rewrite runs under the 312 mark, and any error ends in `FAIL` with nothing changed. `CHANGE_COLUMN` also does nothing on a table without rows.
- `./sakosan migrate` like Laravel: `INFO  Preparing database.` / `Creating migration table` on the first run, then `INFO  Nothing to migrate.` or only the pending migrations with `DONE`, in a new batch (the last batch in the table + 1, so a failed run does not use up a number); `migrate:status` with `Ran at / Batch / Status` (`2026-12-07 00:41:36 [1] Ran`, `Pending`), or `Migration table not found.` without creating anything; `migrate:fresh` drops every table and runs everything again.
- Before `migrate` changes anything (and before `migrate:fresh`) SAKO writes the whole drum on magnetic tape B: `INFO  Drum backed up to tape B, reel 3.` Tape B has 10 reels in a ring, one backup on each, so the last 10 are kept (a header block with the drum size, the time and the reason, then the drum in 1024-word blocks). `./sakosan database:restore` brings back the last one (`database:restore 3`: the third from the end, up to 9): `INFO  Drum restored from tape B, reel 2: the backup before migrate at 2026-12-10 18:14:07.` It reads the whole backup first (an incomplete one leaves the drum as it is), then backs up the drum as it is now on the next reel, which is why backup 10 cannot be restored, and only then writes the drum, so `database:restore 1` undoes a restore. The request counter, the maintenance mode and the log's archive reel stay as they are. The operator no longer copies the drum file: an older copy from before is still in `database/backups`.
- `./sakosan database:resize` after changing the drum size (in the code and in `sako.ini`): the rows keep their numbers and places, the pool gets more or fewer of them and the buffer moves to the new end (zeroed), after a backup on tape B. Until then HTTP requests get 503 and `migrate` refuses. A smaller pool is allowed only when every row in use fits in it, which `database:compact` takes care of.
- `./sakosan database:compact` moves the rows in use to the start of the pool, after a backup on tape B, and says how big a drum they need: `INFO  Drum compacted: 136 of 1428 rows in use, now at the start of the row pool.` and `The drum needs DRUM_WORDS of at least 4096 + 43 x 704 = 34368 words (the rows in use, but no fewer than 704: the buffer behind the pool holds the request bytes).` The pool never gets below 704 rows: the buffer behind it, 2 words a row, also holds the request bytes (4096 bytes, 1408 words with the wipe after the request), so a drum below 34368 words has no room for them (`make build` refuses a smaller `DRUM_WORDS`). Rows move whole and keep their order, and only the links between the rows of one object change: ids, foreign keys and tokens point to ids, not rows, so nothing else does. Drum word 3587 marks how far the rows reach (n + 1: only rows 0 … n−1 may be in use; 0: not known yet, the next request or command counts it). Every new row raises it, a delete leaves it as it is, `compact` sets it exactly. A build whose pool ends below that mark (one with a smaller drum size) answers every HTTP request with 503 (`The drum has rows where this build keeps its request buffer`) and refuses every command, before the request bytes go into its buffer, which would lie on those rows.
- Shrinking the drum: (1) `./sakosan database:compact` with the current build; (2) lower the drum size in the code, not below the printed size (plus room to grow), and build; (3) `./sakosan database:resize`; (4) if you like, lower `beben` in `sako.ini` too. sako.rs reads and writes only that many words of the drum file, and the rest of the file stays as it was: `truncate -s $((3 * N)) database/beben.bin` cuts it. Under `sako -b R:…` the drum file must not be bigger than the data area, so cut it first.
- The log is on magnetic tape H: every request is one 27-word tape block (the path packed three bytes per word), rotated like the `daily` channel: the current log is one reel on tape H with up to 1000 entries (about 86 KB of a reel's ten million characters), so a request changes no reels; when it is full, its entries are streamed block by block to the next of 9 archive reels on tape G (a ring, the last one on drum 98) and tape H starts again. No buffer for the whole set: a chapter has to fit in the ZAM-41's memory. `./sakosan pail [N]` prints the last N entries (20 by default) across reels in `laravel.log` format (`[2026-12-06 20:43:52] local.WARNING: GET /api/nope 404 {"user_id":8}`). No live follow: a running program holds the lock on the tape and the drum.
- `./sakosan make:model Post` (`app/Models/Post.sako` and its migration) and `make:migration create_posts_table` (`database/migrations/`): SAKO writes SAKO code (a model with `id`, `name`, `created_at`, `updated_at` and a migration with the date in its name), and `sakosan` saves the files. Names that are not a valid class name or table name are rejected, and so are models whose 3-letter subroutine is already taken (`Order` → `ORD`, the framework's `READ_WORDS`); `make build` collects the taken names. The table number is the first free one in 1–19 (20 is `migrations`).
- Application commands (`routes/console.sako`, like `routes/console.php`): `./sakosan app:users`, `./sakosan app:admin <id> [--revoke]`. Also `./sakosan inspire`.
- Tests in SAKO: `make test` (or `./sakosan test`) appends `framework/tests` and `tests/Feature` to `./application-dev`, which embeds `sako-dev.ini` (its own drum `database/beben-dev.bin` and tape `storage/logs/laravel-dev.tape`, like `.env.testing`), and prints the result like Pest (`PASS`, `✓`, `Failed asserting that 3 is identical to 4.`, `Tests: 13 passed (42 assertions)`).

**Front end**
- No dependencies (`resources/`, copied to `public/build` and served at `/app`, in English): every screen has its own URL (`/app?done=0`, `/app/users?sort=-tasksCount&page=2`, `/app/users/5`), back and forward work, and the logo leads to the welcome page at `/`. Sign-in and registration, my tasks with stats, filters, editing and descriptions, password change, maintenance screen. An admin gets the user list (sortable columns, also by task count, tasks still to do and their time, filters in the header, pages) and a user page laid out like Jetstream's profile: profile, admin role, a new password without the old one (admins only) and account deletion. Forms have no browser validation: 422 errors come from SAKO and show next to the fields.

## Hash::make in SAKO

SAKO-41-crypt is an ARX construction (add, rotate, XOR) on 24-bit words built from ZAM-41 logical expressions (G 140–151): `A [ X◊Y` (AND), `X+Y` (OR), `-X` (NOT), `X*8` (cyclic rotation). XOR is `R [ X◊(-Y) + (-X)◊Y`. Addition mod 2²⁴ goes in 12-bit halves, because ZAM-41 integer arithmetic stops at ±8388607.

Like bcrypt, it has a salt and a cost: 2^cost passes over the password and the salt. Cost 10 takes about 0.2 s per request. The salt is two numbers from `/dev/urandom` supplied by the operator (`index.cgi`). On the drum a password hash is 19 bytes in the row's byte stream: the cost (1 byte), two salt words (3 bytes each) and a 4-word digest (12 bytes, 96 bits); in the object image it is 7 words. It is not provably secure cryptography, but it is from 1962 and it is salted.

```bash
curl -X POST localhost:7683/api/users -d '{"name":"Ada","email":"ada@zam41.pl","password":"bęben1962"}'
# {"data":{"id":1,"name":"Ada","email":"ada@zam41.pl",...}}          (no password)
curl -X POST localhost:7683/api/login -d '{"email":"ada@zam41.pl","password":"bęben1962"}'
# 201 {"data":{"id":1,"userId":1},"token":"1|2853498-2954068"}
# 422 {"message":"These credentials do not match our records.", ...}  with a wrong password
curl -X PUT localhost:7683/api/password -H 'Authorization: Bearer 1|2853498-2954068' \
     -d '{"old":"bęben1962","new":"taśma1962","repeat":"taśma1962"}'
# 200 {"message":"Password updated."}
# 422 The password is incorrect. / The new field confirmation does not match.
```

The token is `<session id>|<secret>`, and the secret is two numbers from the operator's dice. The `sessions` table stores only a hash of the secret (type 4, cost 1, like SHA-256 in Sanctum). The operator passes the `Authorization` header as the second line of the stream, and Apache has `CGIPassAuth On`.

## How it works

```
browser ─► Apache ─► public/.htaccess (/, /up, /api/*) ─► public/index.cgi ─► ./application ─► drum, tape H
                                                          sh + od + awk        sako -z
```

**The operator** (`public/index.cgi`, for now sh + od + awk) turns `METHOD URI\nAUTHORIZATION\nBODY` into numbers for `CZYTAJ : *B`, and the `[ 322` tokens of the response into UTF-8 characters. It adds two random numbers, the time (`date +%s.%N`) and a hash of the client's IP address for the rate limiter. One day `mod_sed` in Apache will do this.

**Building** (`make build`): the program is split into chapters (`ROZDZIAL`), because under the ZAM-41 compiler (`sako -k`) every chapter has to fit in memory with its code, variables and blocks (32 768 words), and the chapters do not share subroutines [G 211–212]. Data passes between chapters on the drum. `framework/cgi/chapters.awk` gives every chapter exactly the subroutines it reaches. The build's generators move from awk to SAKO: `sakobuild` (`framework/kernel/build.sako`) already writes the taken subroutine names for `make:model`, the models' v3 upgrade calls and field maps (`MAPS_MATCH`) and the test chapters; it reads the files as numbers like `sakostan` and gives back what it generates as `K)◊Z` zbiory, which `framework/cgi/zbiory.awk` writes into `bootstrap/cache`. The build only does work when a source changed (`sakosan` runs it before every command), and the new file replaces the old one by a rename, so a running request keeps the old one. The result is `./application`, a standalone file from `sako -z -k`: ZAM-41 machine code from the sako.rs compiler, run on its emulator, with `sako.ini` embedded (drum `database/beben.bin`, tapes H and G in `storage/logs`). It parses nothing at start, so a request takes about 25 ms instead of 70 ms with the interpreter. `make build SAKO_FLAGS=` builds the interpreted version (also if a chapter ever stops fitting in memory: the compiler then refuses with error 99 and the size of every chapter). `make test` builds `./application-dev` with the tests as chapters, compiled the same way.

```
0   framework/kernel/0-entry.sako    the operator's command (HTTP, CMD, TEST), the request onto the drum,
                                     route stubs ( )=RTS(...) pick the route's chapter (drum 99);
                                     404, 405, 413, 503, /, /up
1   framework/kernel/1-console.sako  sakosan: commands ( )=CMD(...), routes/console.sako, route:list
2   framework/kernel/2-migrate.sako  migrate, migrate:fresh, migrate:status + database/migrations/*
10+ routes/api.sako                  a chapter per "K)◊CHAPTER" group: ( )=APP(GET, TSK(), IDX()) ...
                                     (template framework/kernel/3-http.sako)
60+ tests                            ./application-dev: a chapter per test file
    (each chapter)                   + the subroutines it reaches from framework/ and app/
KONIEC
```

**A model** is a function `TSK(K)` that the framework asks for its description (passed by name, `TSK()`):

| K | meaning |
|---|---|
| 0, 1 | number of fields, table number on the drum |
| 3 | route key: the field that route model binding looks up (0 = id), like `getRouteKeyName()`; `Admin` has `user_id`, so `DELETE /api/admins/5` revokes the role of user 5 |
| 10, 11… | length and letters (ASCII) of the API name |
| 100(J+1) | type of field J: 1 CALKOWITE (integer), 2 ULAMKOWE (float), 3 TEKST (text: UTF-24 in the image, UTF-8 on the drum), 4 password (hashed, hidden), 5 timestamp (day and 1/64 s tick), 6 BAJTY (bytes 0–255), 7 bool (`true`/`false`, one bit in the row), 8 date (a day since 1970, `"2026-12-24"` in JSON as with the `date:Y-m-d` cast), 9 decimal (exact hundredths in the 2-word float, up to ±2 748 779 069.43, `"12.34"` in JSON as with the `decimal:2` cast) |
| +1, +2 | text length, second dimension (password: cost; timestamp: 1 on create, 2 also on update; integer: parent table, i.e. a foreign key, negative for cascade) |
| +3 | rules, added up: 1 required (missing on POST/PUT, null or empty text → 422), 2 unique, 4 nullable (`tasks.description`) |
| +4, +5 / +6, +7 | has min, min / has max, max (for text, min is the length) |
| +8 | fillable: 0 guarded (ignored), 1 yes, 2 only on POST (otherwise 422 prohibited), 3 computed (`withCount`/`withSum`; guarded, in JSON only once computed) |
| +10, +11… | length and letters of the field name |
| +30, +31 | has a default, the default (`DEFF=1 DEF=3`): a number, a bool (0/1), a decimal in units or a date as its day since 1970. A field missing on create gets it, and so does a column added by `CONVERT_TABLE` in the existing rows, like `->default(3)` |

The description lives in a `TABLICA`, where everything from a letter up to `=` or `:` is a comment (G 73), so a schema looks like this:

```
TABLICA (3, 23) : P
TITLE: TYP=3 DL=32 W=0 REQ=1 MINF=0 MIN=0 MAXF=0 MAX=0 FILL=1 DEFF=0 DEF=0
       NAZWA=5 T=116 I=105 T=116 L=108 E=101 0 0 0 0 0 0 0
MINUTES: TYP=1 DL=0 W=0 REQ=0 MINF=1 MIN=0 MAXF=1 MAX=1440 FILL=1 DEFF=0 DEF=0
       NAZWA=7 M=109 I=105 N=110 U=117 T=116 E=101 S=115 0 0 0 0 0
```

**Routes** (`routes/api.sako`): one line per endpoint, `( )=APP(METHOD, MODEL(), CONTROLLER(), GATE())`. The first match wins. `( )=` calls an operational formula with an empty result list, i.e. a procedure without a value (`(A,B)=F(X)` returns two). The order is Laravel's: route, guest without access (401), `throttle` on `APT` routes (429), route model binding (404), gate (401/403), validation (400/422), controller.

```
CALKOWITE : TSK(), LGN(), LGO(), CUR(), PWD(), PUB(), ATH(), SLF(), TOW()
( )=APP(POST,   LGN(), LOG(), PUB())     K) /api/login
( )=APP(POST,   LGO(), OUT(), ATH())     K) /api/logout
( )=APT(GET,    CUR(), UWT(), ATH(), 60) K) /api/user, throttle:60,1
( )=APP(PUT,    PWD(), PWC(), ATH())     K) /api/password
( )=APP(POST,   USR(), STO(), PUB())     K) registration; built-ins: IDX, STO, UPD, DST
( )=APP(PATCH,  USR(), UUP(), UPL())     K) your own account or an admin (UserPolicy)
( )=APT(GET,    TSK(), TIX(), TOW(), 60) K) my tasks (query builder)
( )=APT(POST,   TSK(), TST(), ATH(), 60) K) user_id from the token
```

**A gate** is a function `G(A)` → 1 or 0, where `A` is the drum address of the object from route model binding. The signed-in user is at drum address 5 (0 = guest). You write your own gate the same way as `SLF` in `framework/gates.sako`.

**A model without a table** (`TABELA=0`, like a FormRequest) only parses and validates the body. `LGN` (`/api/login`) and `PWD` (`/api/password`) work this way. Writing to the database is the controller's decision, not the model's.

**Query builder** (`framework/query.sako`), e.g. in `TIX`:

```
( )=DBQ(M())              K) Task::query()
( )=DBW(3, 3, 60.)        K) ->where('minutes', '<=', 60) OP: 1 = 2 < 3 <= 4 > 5 >= 6 <>
( )=DBO(2, 1)             K) ->orderBy('done')            1 ascending, 2 descending
(*L, N) = DBG(0, 1428)    K) ->get(): drum addresses of the objects (at most the whole pool)
```

A model cannot be stored as numbers, so `DBQ` writes the table number and the field layout to the drum. The next steps only need numbers. Text is compared by its first 3 characters in Polish alphabetical order, upper and lower case alike (A, Ł, Z, like `utf8mb4_polish_ci`), and sorting is stable. A bool compares as 0 or 1, a timestamp in ticks since 1970, a date as its day since 1970 and a decimal in hundredths, so a condition on a decimal written in code takes hundredths (`->where('price', '<=', 12.5)` is `1250.`); `?filter[price]=12.5` and `?filter[due_on]=2026-12-24` convert by themselves.

**Relations** are, as in Laravel, plain queries (`framework/query.sako`):

```
(*L, N) = HMN(TSK(), 4, ID)        K) $user->tasks: tasks.user_id (field 4) = id
(A) = HON(TSK(), 4, ID)            K) hasOne: the first one or 0
(B) = BLT(TSK(), A, 4, USR())      K) $task->user: the user's address or 0
( )=JHM(USR(), BA, TSK(), 4)       K) {"id":1,...,"tasks":[...]}  (load('tasks'))
```

**Application commands** (`routes/console.sako`, the counterpart of `routes/console.php`): `( )=CMD(SIGNATURE(), HANDLER())`. The signature is a model without a table whose name is the command's name (`app:users`); `ARG(K)` returns the K-th argument as a number. `( )=H(1)` prints the description, `( )=H(0)` runs the command.

```
$ ./sakosan app:admin 1
  INFO  Ada <ada@zam41.pl> is now an admin.
$ ./sakosan app:users
       1  Ada <ada@zam41.pl>  admin
       2  Jan <jan@zam41.pl>
$ ./sakosan app:nope
  ERROR  Command "app:nope" is not defined.
```

Being an admin is the application's business, not the framework's: the example has an `admins` table, the `ISA` gate (`GET /api/users` for admins only) and the `isAdmin` flag in `GET /api/user` and in the user list. The role is granted with `POST /api/admins {"userId":5}` and revoked with `DELETE /api/admins/5` (the admins' route key is `user_id`).

**A controller** gets `( )=C(MODEL(), A, R)`: `A` is the drum address of the object from `/{id}` (0 without an id), `R` is the address of the object built from the request body. SAKO has no global variables, so the drum is the only shared state.

**The drum** (64k words, `database/beben.bin`):

| address | contents |
|---|---|
| 1 | request counter |
| 2, 3 | salt and token secret for the current request (2 × 24 bits from `/dev/urandom`, signed; the secret in the token is their magnitude, so `id\|a-b` has no minus); zeroed after the request or command |
| 4 | ran out of rows while writing (507) |
| 5, 6 | the signed-in user and their session (from the token), 0 = guest |
| 7, 8 | always 0 (reading a field from a row that does not exist yet) |
| 9 | maintenance mode (`sakosan down`) |
| 10–14 | method, handled, id, resource matched (405), mode |
| 15–19 | rate limit (remaining, limit, `Retry-After`), response status for the log, QUERY method flag |
| 20–61 | resource name from the URI |
| 80, 82 | start and end of the body |
| 84, 86 | query string: start and end in the request bytes |
| 88, 90 | time from the operator (seconds since 1970 with the fraction, a float; fields keep a day and a tick), hash of the client's IP address |
| 92–98 | console: command counter, exact match, number of abbreviation matches, last match, chosen one, kernel action; last archive reel of the log on tape G (0 = none yet) |
| 99 | the chapter of the request's route (chapter 0 picks it with the route stubs) |
| 100–300 | path |
| 312 | a column change is rewriting this table (left behind when the rewrite was interrupted) |
| 313–315 | migration error: character or rows needed (or the table number), row id or rows free, reason (1–5, 7 and 8 column change, 6 table number outside 1–20) |
| 317–320 | migrator: run this migration, mode, pending count, batch of this run |
| 340+T, 360+T | table T exists, next id of table T (1 users, 2 sessions, 3+ application, 20 migrations) |
| 400–463 | status word of each field of the request object: 1 sent, 2 null, 4 × (validation error − 4220) |
| 512–1023 | request object, an object image; zeroed after the request |
| 1024–1088 | plaintext password for `Hash::make` after validation (length and up to 64 characters); zeroed after the request |
| 1536–1855 | query builder state: table, conditions (up to 8), field layout (up to 40), filter texts (up to 4) |
| 1856–1983 | rate limiter: 32 keys (user, guest IP, 5000000+id for login attempts), counter, window start |
| 1984–2047 | console: current namespace while listing |
| 2048–2761 | eager loading: `hasOne` per pool row, two 12-bit entries a word (the child's row number + 1) |
| 1104–1523 | row format v3: a map per table (21 words, written by `migrate`): the version and where each field sits in its rows, with its kind (value, bool, index) |
| 2944–3455 | a second object image (updates, sessions, migrations) |
| 3456–3519 | status word of each field of the second object image (2: null, 4: changed by the update) |
| 3520–3583 | computed fields filled in this request (`withCount`/`withSum`): word J holds the table whose field J was computed |
| 3584, 3585 | pool geometry written by `migrate`: drum size and number of rows (another value than the code's constants: 503 and `migrate` refuses, like old rows) |
| 3586 | the last reel with a drum backup on tape B, + 1 (0 = none yet) |
| 3587 | how far the rows reach: n + 1 when only rows 0 … n−1 of the pool may be in use (0 = not known yet); raised by every new row, set exactly by `database:compact` |
| 2762–2943, 3588–3839 | free (room for the application to grow) |
| 3840–4007 | foreign keys of the tables (refreshed on every `migrate`) |
| 4008–4095 | test counters (`./application-dev` only) |
| 4096–62643 | pool of 1428 rows × 41 words shared by all tables (on a 64k drum; the pool and the buffer are computed from the drum size, which the code and `sako.ini` must agree on) |
| 62644–65535 | buffer, 2 words per pool row, used only during a request: the request bytes three per word (zeroed after the request), the two sort arrays of a query, delete marks, a `hasMany` list, the row links during `database:compact` |

An object image (the request object at 512, a second one at 2944) has fixed offsets: `[table, (unused), field 0 (id), field 1, …]`, and what a field's value means (sent, null) is in the image's status words (one word per field instead of 2^J masks, which stopped at 23 fields; a model can now have up to 40, the query builder's field layout); CALKOWITE takes 1 word, ULAMKOWE 2, a timestamp 2 (day, tick), a bool 1 (0 or 1), a date 1, a decimal 2 (hundredths), a password hash 7, TEKST 1 + its length (one code point per word), BAJTY 1 + its length (one byte per word). In the pool an object is a v3 row, packed from an image by `PACK_OBJECT` and unpacked by `UNPACK_OBJECT`. It starts with a fixed part at fixed offsets: the id, then the NOT NULL numbers (2-word ones first), then the bools, two bits each, eleven to a word (`00` null, `10` false, `11` true), then an index for every other field and an end index. An index is a byte address (3 × word + byte), so a field's length is the next index minus its own, and a zero length is null. The data of those fields follows: nullable numbers, then one stream of bytes with every text (UTF-8), password hash (19 bytes) and bytes field one after another. Nothing takes room it does not use: a null nullable field, an empty text, padding between fields. The fixed part has to fit in the first row (40 words), which `Schema::create` checks. A single field is read without walking the model (`ROW_FIELD`): where each field of each table sits is a map on the drum (5200–5619) that `migrate` writes, with its kind (value, bool, index) and offset. Drums with older rows get 503 with "Run ./sakosan migrate" for every HTTP request until `migrate` converts them: rows of row format v2 (64 words from 8192) are rewritten in place before anything else, object by object through the image into the new pool, which starts below the old one (`framework/upgrade.sako`, for every model with a table, listed by `make`). Up to 99 v2 rows fit that way; a bigger v2 drum, an older format (convert it with laravel.sako `bad3009` first) or another drum size is refused with nothing changed.

A pool row is 41 words. Word 0 is `T·2¹⁸ + the next row's number` (1–1428, 0 ends the chain) in the head of an object of table T, the same negated in a continuation, and 0 in a free row; the id is word 1. Every row of a chain carries 40 words of the object (its words 1–40), so offset L lies in row L/40 of the chain, word 1 + L mod 40 (`LAD`; `LAW` for writing appends the first free row when the chain ends). Rows are added only for what is written: a user takes 1 row, a task without a description 1, a 400-character description about 4 (ASCII) to 7 (Polish letters).

Why 41 words: tasks are the most numerous objects, and the row was chosen for how many of them fit (spec chapter 9.13 in the workspace). With the v3 row (UTF-8, no directory entries for fixed fields and bools) a user and most tasks fit in one 41-word row, the pool holds 1428 rows instead of 896, and a scan of the whole pool is 1.59× the old one. The row length is odd because the table mark and the link share word 0: a continuation then carries an even number of words (40), so a 2-word number at an even offset never crosses a row. 41 is also a nod to the ZAM-41.

```
rows (no, type, next): (0, 1, -)                    Ada: the whole user in one row (email in bytes)
                       (3, 3, -)                    a task without a description
                       (4, 3, 5) (5, -3, 6) … (10, -3, -)   a 400-character description
```

## Directories

The layout of a Laravel project (laravel/laravel); `framework/` plays the part of `vendor/laravel/framework`.

```
app/
  Console/Commands/   application commands: AdminCommand (app:admin), UsersCommand (app:users)
  Http/Controllers/   TaskController, UserController, CurrentUserController
  Models/             Task, Admin (User and Session come with the framework, framework/models)
  Policies/           TaskPolicy, UserPolicy (the gates)
bootstrap/cache/      the glued build (build.sako, kernel.sako), in .gitignore
database/
  migrations/         0001_01_01_000000_create_users_table, create_tasks_table, …
  beben.bin           the drum, like database.sqlite (beben-dev.bin for tests, backups/ tape B reels)
framework/            the framework: kernel, routing, schema, query, json, http, controllers, views,
                      log, make, testing, cgi; models/ (users, sessions, command signatures), tests/
public/               DocumentRoot: .htaccess, index.cgi, build/ (resources/ copied by make build)
resources/            views/*.blade.html: the views of / and /up (sakoblade); views/index.html, js/app.js,
                      css/app.css: the front end at /app
routes/               api.sako (routes/api.php), console.sako (routes/console.php)
storage/
  logs/               the log: tape H (laravel.0.tape), its archive on tape G (laravel-archive.0…8.tape), sako.log
  framework/tmp/      the operator's temporary files
tests/Feature/        TaskTest.sako (the framework's own tests are in framework/tests)
docker/               Dockerfile (sako.rs from GitHub + httpd:2.4), apache.conf, entrypoint
sako.ini              the machine configuration, like .env, embedded in ./application
sako-dev.ini          the dev/test machine, like .env.testing, embedded in ./application-dev
sakosan               artisan: the operator (make build, command bytes on the input, files, make test)
sakostan.ini          the machine for sakostan (make stan): no drum, no tapes
Makefile              make up, make sako, make build, make test, make stan
```

## Your own application

Like `laravel new`: clone or fork this repository. The example application (tasks with admins) is the starting point, and framework updates come with `git pull upstream`.

```bash
git clone https://github.com/mblajek/laravel.sako my-app && cd my-app
git remote rename origin upstream        # later: git pull upstream master
make up                                  # Apache + sako in a container, http://localhost:7683
./sakosan migrate
./sakosan make:model Post                # app/Models/Post.sako + database/migrations/…_create_posts_table.sako
./sakosan migrate
make build                               # sakosan does it too, before every command
make test                                # without sako here, build and test run in the container
make sako                                # optional: the pinned sako (docker/Dockerfile SAKO_REF) in bin/sako,
                                         # a static binary, so make and sakosan run without the container
make stan                                # sakostan: characters outside KW6, K)◊T texts against their numbers
```

Fields go into the model (`app/Models/Post.sako`), the endpoints into `routes/api.sako`: `( )=APP(GET, POS(), IDX(), PUB())`. To start without the example, delete `app/Models/Task.sako` and `Admin.sako`, the controllers, policies and commands in `app/`, the example's migrations (keep `0001_01_01_000000_create_users_table`), the routes in `routes/api.sako` and `routes/console.sako`, `tests/Feature/TaskTest.sako` and the front end in `resources/` (keep the `*.blade.html` views), then run `./sakosan migrate:fresh`. Without the example the build and the framework's tests still pass.

## The language

SAKO tells subroutines apart by their first 3 characters and variables by their first 4. That is the language, not something to fix later, hence `TSK`, `IDX`, `TUP`.

## Limitations (for now)

- The whole database is 1428 rows (on a 64k drum). `find` and queries scan the whole pool (there are no indexes). An object has at most 512 logical words (that is what the request object holds), a request body 4096 bytes.
- Queries: up to 8 conditions, up to 4 text filters of 39 characters, models up to 40 fields (a model description holds a 12-character name). Foreign keys: up to 3 per table, in tables 1–20.
- `make:migration` refers to a model named by the first 3 letters (`create_posts_table` → `POS`), because the model describes the table. Without that subroutine it refuses (`The model function TAG does not exist`) instead of writing a migration that would not build; `make:model` writes the model and its migration together.
- The log keeps 10 × 1000 entries (tape H and 9 reels on tape G); the end of the set is found by reading reel 0 through, because `POSUN` past the end of the tape is an error.
- Floats in JSON have 4 decimal places; the parser has no exponent.
- One request at a time: the drum is locked while the program runs.

## Next

- The ZAM-41 compiler (`sako -k`, sako.rs) takes the whole program: chapters overlap in memory [G 215–216], and each fits in 856–32 768 (the tightest, users, has 6 766 words to spare). `make test SAKO="sako -k"` passes, and the compiled `./application` answers a sequence of requests and commands with output and drum identical to the interpreter. Calls of formal functions go through `MODEL_VALUE` and `GATE_VALUE`, because every such call compiles into a branch for every function passed by name in the chapter, and the main program has no blocks, because the compiler reserves those in every chapter. Subroutine blocks are static and add up, so routines that never run at the same time share one: one request buffer for HTTP and the console, a key and a value in one block in the JSON parser, bytes unpacked straight into the caller's block. Next: a typical ZAM-41 left a program 856–15 872 (`PAO : 15872`); 5 of the 10 chapters fit that today (0, migrate and three test chapters).
- Token expiry.
- Replacing `od`/`awk` with `mod_sed` in Apache.
- `sakosan route:cache`: a SAKO → SAKO route compiler.

## License

MIT.
