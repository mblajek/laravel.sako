#!/bin/sh
# Laravel SAKO: operator ZAM-41. Tymczasowa integracja CGI (sh + od + awk).
# Wejście aplikacji: wiersz HTTP, dwie liczby losowe, liczba bajtów N+1, bajty "METODA URI\nAUTHORIZATION\nTREŚĆ" jako
# liczby dziesiętne zakończone zerem, wiersz z gwiazdką (CZYTAJ : *B).
# Wyjście: nagłówki bez zmian, w treści tokeny "[ NN" zamieniane na znaki UTF-8.
cd "$(dirname "$0")/.." || exit 1
export LC_ALL=C
mkdir -p var/tmp var/log
t=var/tmp/req.$$
# Kostka operatora: dwie liczby 0-65535 na sól dla Hash::make.
set -- $(od -An -N4 -tu2 /dev/urandom)

{
    printf '%s %s\n%s\n' "$REQUEST_METHOD" "$REQUEST_URI" "$HTTP_AUTHORIZATION"
    if [ "${CONTENT_LENGTH:-0}" -gt 0 ]; then head -c "$CONTENT_LENGTH"; fi
} | od -An -v -tu1 | awk -v r1="$1" -v r2="$2" '
    BEGIN { print "HTTP"; print r1; print r2 }
    { for (i = 1; i <= NF; i++) b[n++] = $i }
    END { print n + 1; for (i = 0; i < n; i++) printf "%s ", b[i]; print 0; print "*" }
' > "$t.in"

if ./application < "$t.in" > "$t.out" 2> "$t.err"; then
    awk -f framework/cgi/decode.awk "$t.out"
else
    printf 'Status: 500\nContent-Type: application/json\n\n'
    awk 'BEGIN { printf "{\"message\":\"Server Error\",\"post_mortem\":\"" }
        { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s\\n", $0 }
        END { print "\"}" }' "$t.err"
    cat "$t.err" >> var/log/sako.log
fi
rm -f "$t.in" "$t.out" "$t.err"
