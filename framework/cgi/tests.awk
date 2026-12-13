# Laravel SAKO: make test. Turns framework/tests/*.sako and tests/Feature/*.sako into chapters
# of ./application-dev, one per file from chapter 60 on (chapter 0 jumps to 60 on TEST): every
# chapter holds only the subroutines its tests reach, so it fits in the ZAM-41's memory. The
# counters wait on the drum (8104...). For each file all tests run silently first (TRN), then
# PASS/FAIL with the file name (TFL) and one line per test (TRP), like Pest; the last chapter
# prints the summary (TSU). A test is every "PODPROGRAM : ( )=NAME(X)" subroutine in a test file.
# The generated code is KW6 (framework/cgi/kw6text.awk): the file name goes as a K)◊T text.
function flush(   i, tn) {
    print "ROZDZIAL " (60 + nf)
    tn = sprintf("T%03d", 60 + nf)
    print "K) MAKE TEST: TESTY Z " comment(file) " (WYGENEROWANE)"
    print "CALKOWITE : MODE, " tn
    print "MODE = 0"
    if (nf == 0) print "( )=TBG(MODE)"
    print "( )=TFS(MODE)"
    for (i = 1; i <= n; i++) print "( )=TRN(" t[i] "())"
    print "( )=TFL(MODE)"; ktext(tn, file); print "( )=PPK(*" tn ")"; print "LINIA"
    print "( )=TFS(MODE)"
    for (i = 1; i <= n; i++) print "( )=TRP(" t[i] "())"
    nf++
    if (nf == total) { print "( )=TSU(MODE)"; print "STOP NASTEPNY" }
    else print "IDZ DO ROZDZIALU " (60 + nf)
    n = 0
}
BEGIN {
    # files that hold at least one test: only those become chapters
    for (k = 1; k < ARGC; k++) {
        while ((getline l < ARGV[k]) > 0) if (l ~ /^PODPROGRAM : \( \)=[A-Z][A-Z0-9]*\(X\)/) { total++; break }
        close(ARGV[k])
    }
}
FNR == 1 { if (n) flush(); file = FILENAME }
/^PODPROGRAM : \( \)=[A-Z][A-Z0-9]*\(X\)/ { match($0, /=[A-Z][A-Z0-9]*\(/); t[++n] = substr($0, RSTART + 1, RLENGTH - 2) }
END { if (n) flush() }
