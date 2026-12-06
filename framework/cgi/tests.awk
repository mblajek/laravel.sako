# Laravel SAKO: make test. Z plików */tests/*.sako robi fragment programu głównego
# (etykieta 900, za 4-end): dla każdego pliku najpierw wszystkie testy po cichu
# (TRN), potem PASS/FAIL z nazwą pliku (TFL) i wiersz każdego testu (TRP), jak Pest.
# Test to każdy podprogram "PODPROGRAM : ( )=NAZWA(X)" w pliku testów.
function flush(   i) {
    print "( )=TFS(MODE)"
    for (i = 1; i <= n; i++) print "( )=TRN(" t[i] "())"
    print "( )=TFL(MODE)"; print "TEKST"; print file; print "LINIA"
    print "( )=TFS(MODE)"
    for (i = 1; i <= n; i++) print "( )=TRP(" t[i] "())"
    n = 0
}
BEGIN { print "K) ---------------- MAKE TEST: TESTY (FRAGMENT WYGENEROWANY) ----------------"; print "900) ( )=TBG(MODE)" }
FNR == 1 { if (n) flush(); file = FILENAME }
/^PODPROGRAM : \( \)=[A-Z][A-Z0-9]*\(X\)/ { match($0, /=[A-Z][A-Z0-9]*\(/); t[++n] = substr($0, RSTART + 1, RLENGTH - 2) }
END { if (n) flush(); print "( )=TSU(MODE)"; print "SKOCZ DO 999" }
