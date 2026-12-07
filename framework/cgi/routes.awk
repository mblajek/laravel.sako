# Laravel SAKO: make build. routes/api.sako -> the route chapters.
# A ZAM-41 chapter has to fit in memory with its code and blocks, so the routes are spread over
# chapters (from 10 on): a "K) #CHAPTER" line in routes/api.sako starts the next one; without
# such lines every model gets a chapter of its own. Output:
#   stdout       the HTTP chapters: "ROZDZIAL n" + the template (tpl, framework/kernel/3-http.sako)
#                with "K) #ROUTES" replaced by that chapter's route lines
#   stubs        ( )=RTS(METHOD, MODEL(), LIMIT, CHAPTER) for every route: chapter 0 picks the
#                chapter of the request with them, route:list prints them (no controllers inside)
# CALKOWITE lines keep only the names a chapter uses, so it pulls in no other controllers.
function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
function fname(s) { s = trim(s); sub(/\(\)$/, "", s); return s }
/^CALKOWITE *:/ {
    s = $0; sub(/^CALKOWITE *: */, "", s)
    n = split(s, d, ",")
    for (i = 1; i <= n; i++) { x = trim(d[i]); if (x ~ /\(\)$/) declared[fname(x)] = 1 }
    next
}
/^K\) #CHAPTER/ { if (nr > 0) markers++; anymarker = 1; next }
/^\( \)=(APP|APT)\(/ {
    s = $0; sub(/^\( \)=[A-Z]+\(/, "", s); sub(/\) *$/, "", s)
    n = split(s, a, ",")
    nr++
    route[nr] = $0; rmet[nr] = trim(a[1]); rmod[nr] = fname(a[2])
    rlim[nr] = (n >= 5) ? trim(a[5]) : 0; rmark[nr] = markers
    next
}
function decl_line(text,   x, out) {
    out = ""
    for (x in declared) if (index(text, x "(") > 0) out = out (out == "" ? "" : ", ") x "()"
    return out == "" ? "" : "CALKOWITE : " out
}
END {
    # group of every route, chapters numbered in the order the groups first appear
    for (r = 1; r <= nr; r++) {
        if (anymarker) g = "m" rmark[r]; else g = "o" rmod[r]
        if (!(g in chap)) { chap[g] = 10 + ng; order[ng++] = g }
        rgrp[r] = g
    }
    print "K) ZASLEPKI TRAS Z ROUTES/API.SAKO (WYGENEROWANE PRZEZ MAKE BUILD)" > stubs
    mods = ""
    for (r = 1; r <= nr; r++) mods = mods rmod[r] "(\n"
    dl = decl_line(mods)
    if (dl != "") print dl > stubs
    for (r = 1; r <= nr; r++)
        printf "( )=RTS(%s, %s(), %s, %d)\n", rmet[r], rmod[r], rlim[r], chap[rgrp[r]] > stubs
    while ((getline t < tpl) > 0) tl[++ntl] = t
    for (k = 0; k < ng; k++) {
        g = order[k]; body = ""
        for (r = 1; r <= nr; r++) if (rgrp[r] == g) body = body route[r] "\n"
        print "ROZDZIAL " chap[g]
        for (i = 1; i <= ntl; i++) {
            if (tl[i] ~ /^K\) #ROUTES/) {
                dl = decl_line(body)
                if (dl != "") print dl
                printf "%s", body
            } else print tl[i]
        }
    }
}
