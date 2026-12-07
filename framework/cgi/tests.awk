# Laravel SAKO: make test. Turns framework/tests/*.sako and tests/Feature/*.sako into a fragment of the main program
# (label 900, after 4-end): for each file all tests run silently first (TRN), then
# PASS/FAIL with the file name (TFL) and one line per test (TRP), like Pest.
# A test is every "PODPROGRAM : ( )=NAME(X)" subroutine in a test file.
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
