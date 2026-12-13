# Laravel SAKO: make build. Every migration file (a fragment of the main program) is
# wrapped by the migrator:
#   ( )=MGB(YYMMDD, HHMMSS, Mnn())          the id comes from the file name
#   CZYTAJ Z BEBNA OD 317 : MRUN            1 = run this migration now
#   GDY MRUN = 1 : a, INACZEJ b
#   a) ... the migration's own code ...
#   ( )=MGE(YYMMDD, HHMMSS, Mnn())          record it in the migrations table, print DONE
#   b) ...
# Mnn is a generated subroutine printing the migration's name and the dots up to the
# status column (none when the name reaches it). The old banner ("SPACJA 2", "TEKST", name right
# before an SCH call) is dropped, since the migrator prints the name now; make:migration no longer
# writes it, but migrations made before may still have it. Labels: 7000 + 2k - 1 and 7000 + 2k.
# Output: the fragment on stdout, the Mnn subroutines into the subs file. The generated code is KW6
# (framework/cgi/kw6text.awk): the name goes as a K)◊T text, in the comment "_" is "-".
function sch(i) { return line[i] ~ /\( \)=SCH\([A-Z][A-Z0-9]*\(\), *[A-Z0-9]+\)/ }
function banner(i) {
    if (line[i] == "SPACJA 2" && line[i + 1] ~ /^TEKST *$/ && i + 3 <= n && sch(i + 3)) return 1
    if (line[i] ~ /^TEKST *$/ && i > 1 && line[i - 1] == "SPACJA 2" && i + 2 <= n && sch(i + 2)) return 1
    if (i > 2 && line[i - 1] ~ /^TEKST *$/ && line[i - 2] == "SPACJA 2" && i + 1 <= n && sch(i + 1)) return 1
    return 0
}
function flush(   i, name, p, d, t, m, a, b) {
    name = file; sub(/.*\//, "", name); sub(/\.sako$/, "", name)
    if (split(name, p, "_") < 5 || p[1] !~ /^[0-9]{4}$/ || p[4] !~ /^[0-9]{6}$/) {
        print "migrations.awk: " file ": the name must start with YYYY_MM_DD_HHMMSS_" > "/dev/stderr"; exit 1
    }
    d = (p[1] % 100) * 10000 + p[2] * 100 + p[3]; t = p[4] + 0
    k++; m = sprintf("M%02d", k); a = 7000 + 2 * k - 1; b = 7000 + 2 * k
    print "K) MIGRACJA " comment(name) " (OPAKOWANIE Z MAKEFILE)"
    print "( )=MGB(" d ", " t ", " m "())"
    print "CZYTAJ Z BEBNA OD 317 : MRUN"
    print "GDY MRUN = 1 : " a ", INACZEJ " b
    print a ") MRUN = 0"
    for (i = 1; i <= n; i++) if (!banner(i)) print line[i]
    print "( )=MGE(" d ", " t ", " m "())"
    print b ") MRUN = 0"
    print "PODPROGRAM : ( )=" m "(X)" > subs
    print "CALKOWITE : X, I, N, T001" > subs
    print "SPACJA 2" > subs
    ktext("T001", name, subs)
    print "( )=PPK(*T001)" > subs
    print "SPACJA 1" > subs
    # a name too long for the status column gets no dots (the loop runs at least once)
    print "N = " (86 - length(name)) " - X" > subs
    print "GDY N > 0 : 1, INACZEJ 2" > subs
    print "1) *) ( )=PCH(46)" > subs
    print "POWTORZ : I=1(1)N" > subs
    print "2) WROC" > subs
    n = 0
}
FNR == 1 { if (n) flush(); file = FILENAME }
{ line[++n] = $0 }
END { if (n) flush() }
