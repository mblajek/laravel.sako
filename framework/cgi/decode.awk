# Laravel SAKO: dekoder wyjścia aplikacji (LC_ALL=C, bajty).
# Nagłówki CGI przechodzą bez zmian (chyba że raw=1). W treści token "[" + liczba
# (z PCH: TEKST "[" i DRUKUJ (3)) to znak Unicode o tym numerze, zapisany w UTF-8.
function u8(c) {
    if (c == 0) return ""
    if (c < 128) return sprintf("%c", c)
    if (c < 2048) return sprintf("%c%c", 192 + int(c / 64), 128 + c % 64)
    return sprintf("%c%c%c", 224 + int(c / 4096), 128 + int(c / 64) % 64, 128 + c % 64)
}
!raw && !body { print; if ($0 == "") body = 1; next }
{
    s = $0; o = ""
    while (match(s, /\[ *[0-9]+/)) {
        o = o substr(s, 1, RSTART - 1) u8(substr(s, RSTART + 1, RLENGTH - 1) + 0)
        s = substr(s, RSTART + RLENGTH)
    }
    print o s
}
