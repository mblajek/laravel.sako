# Laravel SAKO: sakosan's file writer (LC_ALL=C, bytes). A SAKO program cannot write files, so it
# asks the operator: "K)◊Z POCZATEK PATH" starts a file (zbiór, the old word for a file), the lines
# up to "K)◊Z KONIEC" are its contents. Both are SAKO comments in KW6, so the whole output of
# make:model is KW6. PATH is written like a K)◊T text (KW6-TEKSTY-SAKOSTAN.md 4.2): letters are
# lower case, ◊P makes the next word capitalized, ◊W upper case, ◊M lower case again, ◊- is "_",
# so APP/◊P MODELS/◊P POST.SAKO is app/Models/Post.sako.
#   -v list=1   print only the decoded paths, one per line (sakosan checks them before writing)
#   -v dir=D    paths are relative to the directory D (make: sakobuild's files in bootstrap/cache)
#   otherwise   write the files, print every other line
BEGIN { LOZ = "\342\227\212"; START = "K)" LOZ "Z POCZATEK "; END_ = "K)" LOZ "Z KONIEC" }
function kw6path(s,   o, i, c, d, up, cap, n, eat) {
    sub(/ +$/, "", s); o = ""; up = 0; cap = 0; i = 1
    while (i <= length(s)) {
        if (substr(s, i, 3) == LOZ) {
            d = substr(s, i + 3, 1); i += 4; eat = 1
            if (d == "W") { up = 1; cap = 0 }
            else if (d == "M") { up = 0; cap = 0 }
            else if (d == "P") { up = 0; cap = 1 }
            else if (d ~ /[0-9]/) {
                n = d
                while (substr(s, i, 1) ~ /[0-9]/) { n = n substr(s, i, 1); i++ }
                o = o sprintf("%c", n + 0)
            } else {
                eat = 0
                if (d == "-") o = o "_"; else if (d == "(") o = o "{"; else if (d == ")") o = o "}"
                else o = o "?"
                if (cap == 2) cap = 0
            }
            if (eat && substr(s, i, 1) == " ") i++
            continue
        }
        c = substr(s, i, 1); i++
        if (c ~ /[A-Z]/) {
            if (cap == 1) { o = o c; cap = 2 }
            else if (cap == 2 || !up) o = o tolower(c)
            else o = o c
        } else { if (cap == 2) cap = 0; o = o c }
    }
    return o
}
# the file is created at once, so an empty zbiór gives an empty file
index($0, START) == 1 {
    f = kw6path(substr($0, length(START) + 1)); if (dir != "") f = dir "/" f
    if (list) print f; else printf "" > f
    next
}
$0 == END_ { if (f != "" && !list) close(f); f = ""; next }
list { next }
f != "" { print > f; next }
{ print }
