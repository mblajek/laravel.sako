# Laravel SAKO: make build. A chapter of a ZAM-41 program has its own subroutines: those of
# another chapter are out of reach [G 212], and the whole chapter (code, variables, blocks)
# has to fit in memory. So every chapter gets exactly the subroutines it can reach.
# Arguments: the library files (all subroutines: framework, app, migration names, taken names,
# tests). -v mains=FILE: the main programs, each starting with a "ROZDZIAL n" line.
# Output: every chapter (ROZDZIAL, main program, reachable subroutines in library order), KONIEC.
# A reference is a name followed by "(" in code: a call, or a function passed by name (TSK());
# comments, the line after TEKST, TEKST WIERSZY n lines and TABLICA data do not count.
function unit_name(s) {
    sub(/^PODPROGRAM *: */, "", s)
    if (s ~ /^\(/ && index(s, "=") > 0) sub(/^[^=]*= */, "", s)
    match(s, /^[A-Z][A-Z0-9]*/)
    return substr(s, 1, RLENGTH)
}
# names followed by "(" in the code lines of text, appended to the array out (as keys)
function refs(text, out,   n, l, i, s, raw, table, body, w) {
    n = split(text, l, "\n"); raw = 0; table = 0
    for (i = 1; i <= n; i++) {
        s = l[i]; sub(/^[ \t]+/, "", s)
        if (raw > 0) { raw--; continue }
        if (table) { if (s ~ /^\*[ \t]*$/) table = 0; continue }
        if (s ~ /^K\)/) continue
        body = s; sub(/^[0-9]+\) */, "", body)
        if (body ~ /^TEKST +WIERSZY +[0-9]+/) { split(body, w, / +/); raw = w[3] + 0; continue }
        if (body ~ /^TEKST *:? *$/) { raw = 1; continue }
        if (body ~ /^TABLICA/) table = 1
        while (match(body, /[A-Z][A-Z0-9]* *\(/)) {
            w[1] = substr(body, RSTART, RLENGTH); sub(/ *\($/, "", w[1])
            out[w[1]] = 1
            body = substr(body, RSTART + RLENGTH)
        }
    }
}
# Splitting into subroutines: a line printed by TEKST (make:model prints "PODPROGRAM :") is text,
# not a header, so the raw lines after TEKST are counted here too.
FNR == 1 { cur = ""; raw = 0 }
{
    if (raw > 0) { raw--; if (cur != "") text[cur] = text[cur] $0 "\n"; next }
    if (/^PODPROGRAM *:/) { cur = unit_name($0); if (!(cur in text)) order[++nu] = cur; text[cur] = "" }
    if (cur != "") text[cur] = text[cur] $0 "\n"
    s = $0; sub(/^[ \t]+/, "", s); sub(/^[0-9]+\) */, "", s)
    if (s ~ /^TEKST +WIERSZY +[0-9]+/) { split(s, w, / +/); raw = w[3] + 0 }
    else if (s ~ /^TEKST *:? *$/) raw = 1
}
function chapter(header, main,   r, todo, nt, seen, x, i, k) {
    if (main == "") return
    print header
    printf "%s", main
    split("", r); refs(main, r)
    split("", seen); nt = 0
    for (x in r) if (x in text) todo[++nt] = x
    while (nt > 0) {
        x = todo[nt--]
        if (x in seen) continue
        seen[x] = 1
        for (k in ur) delete ur[k]
        refs(text[x], ur)
        for (k in ur) if ((k in text) && !(k in seen)) todo[++nt] = k
    }
    for (i = 1; i <= nu; i++) if (order[i] in seen) printf "%s", text[order[i]]
}
END {
    header = ""; main = ""
    while ((getline line < mains) > 0) {
        if (line ~ /^ROZDZIAL /) { chapter(header, main); header = line; main = ""; continue }
        main = main line "\n"
    }
    chapter(header, main)
    print "KONIEC"
}
