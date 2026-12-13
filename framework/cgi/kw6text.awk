# Laravel SAKO: make build. Helpers for awk scripts that write SAKO, so that the generated code is
# KW6 too (sako.rs 1.1.0 checks the whole build with --rygor Z:KW6). LC_ALL=C, bytes, ASCII text.
#   kw6(s)          s written like a K)◊T text (KW6-TEKSTY-SAKOSTAN.md 4.2): lower case letters as
#                   they are, an upper case letter as ◊P (the rest of its word is lower case), "_" as
#                   ◊-, other characters outside KW6 as ◊code, a space at the end as ◊32
#   comment(s)      s for a plain K) comment: upper case, "_" as "-"
#   ktext(name, s)  K)◊T comment, TABLICA name with the UTF-8 bytes of s three to a word (as PPK
#                   reads them, sakostan checks them) and the line *, to stdout or to file out
BEGIN {
    LOZ = "\342\227\212"
    for (i = 1; i < 256; i++) ORD[sprintf("%c", i)] = i
    KW6SELF = " .()+*-/,:=['?]>0123456789"
}
function kw6(s,   o, i, c, n) {
    o = ""; n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c ~ /[a-z]/) o = o toupper(c)
        else if (c ~ /[A-Z]/) o = o LOZ "P " c
        else if (c == "_") o = o LOZ "-"
        else if (c == " " && i == n) o = o LOZ "32"
        else if (index(KW6SELF, c)) o = o c
        else o = o LOZ ORD[c] " "
    }
    return o
}
function comment(s) { s = toupper(s); gsub(/_/, "-", s); return s }
function emit(line, out) { if (out == "") print line; else print line > out }
function ktext(name, s, out,   nb, i, w, v, k, row, nw) {
    emit("K)" LOZ "T " kw6(s), out)
    nb = length(s); nw = int((nb + 2) / 3)
    emit("TABLICA (" nw ") : " name, out)
    row = nb; k = 1
    for (i = 1; i <= nb; i += 3) {
        v = (ORD[substr(s, i, 1)] % 128) * 65536 + (i + 1 <= nb ? ORD[substr(s, i + 1, 1)] : 0) * 256 \
            + (i + 2 <= nb ? ORD[substr(s, i + 2, 1)] : 0)
        if (ORD[substr(s, i, 1)] > 127) v = -v
        if (k % 8 == 0) { emit(row, out); row = v } else row = row " " v
        k++
    }
    emit(row, out)
    emit("*", out)
}
