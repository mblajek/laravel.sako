# Laravel SAKO: the application's output decoder (LC_ALL=C, bytes).
# CGI headers pass unchanged (unless raw=1). In the body a "[" + number token
# (from PCH: TEKST "[" and DRUKUJ (3)) is the Unicode character with that number, written as UTF-8,
# and "[" + a negative number (from PBT) is one raw byte. Under sako.rs 1.1.x every output byte
# is a number on its own line, and this decoder shrinks to numbers -> bytes.
function u8(c) {
    if (c == 0) return ""
    if (c < 128) return sprintf("%c", c)
    if (c < 2048) return sprintf("%c%c", 192 + int(c / 64), 128 + c % 64)
    if (c < 65536) return sprintf("%c%c%c", 224 + int(c / 4096), 128 + int(c / 64) % 64, 128 + c % 64)
    return sprintf("%c%c%c%c", 240 + int(c / 262144), 128 + int(c / 4096) % 64, 128 + int(c / 64) % 64, 128 + c % 64)
}
!raw && !body { print; if ($0 == "") body = 1; next }
{
    s = $0; o = ""
    while (match(s, /\[ *-?[0-9]+/)) {
        t = substr(s, RSTART + 1, RLENGTH - 1) + 0
        o = o substr(s, 1, RSTART - 1) (t < 0 ? sprintf("%c", -t) : u8(t))
        s = substr(s, RSTART + RLENGTH)
    }
    print o s
}
