# Laravel SAKO: make build. Migrations (fragments of the main program) get a migrator:
# every "( )=SCH(MODEL(), FRSH)" becomes "( )=MIG(MODEL(), Mnn())", where Mnn is a
# generated subroutine printing the migration's name and the dots up to the status column.
# This way MIG decides what to print: migrate (pending only), migrate:fresh, migrate:status.
# The name comes from the banner right before the call ("SPACJA 2", "TEKST", name); the
# banner is removed, and without it the name is the file name. Other lines of a migration
# (other TEKST and SPACJA too) pass unchanged.
# Output: the fragment on stdout, the Mnn subroutines into the subs file.
function sch(i) { return line[i] ~ /\( \)=SCH\([A-Z][A-Z0-9]*\(\), *[A-Z0-9]+\)/ }
function flush(   i, name, base, model, m, dots) {
    base = file; sub(/.*\//, "", base); sub(/\.sako$/, "", base)
    for (i = 1; i <= n; i++) {
        if (line[i] == "SPACJA 2" && line[i + 1] ~ /^TEKST *$/ && i + 3 <= n && sch(i + 3)) continue
        if (line[i] ~ /^TEKST *$/ && line[i - 1] == "SPACJA 2" && i + 2 <= n && sch(i + 2)) continue
        if (i > 2 && line[i - 1] ~ /^TEKST *$/ && line[i - 2] == "SPACJA 2" && sch(i + 1)) continue
        if (!sch(i)) { print line[i]; continue }
        name = (i > 3 && line[i - 2] ~ /^TEKST *$/ && line[i - 3] == "SPACJA 2") ? line[i - 1] : base
        k++; m = sprintf("M%02d", k)
        match(line[i], /SCH\([A-Z][A-Z0-9]*\(\)/); model = substr(line[i], RSTART + 4, RLENGTH - 4)
        print "( )=MIG(" model ", " m "())"
        dots = 86 - length(name)
        print "PODPROGRAM : ( )=" m "(X)" > subs
        print "CALKOWITE : X, I" > subs
        print "SPACJA 2" > subs
        print "TEKST" > subs
        print name > subs
        print "SPACJA 1" > subs
        print "*) ( )=PCH(46)" > subs
        print "POWTORZ : I=1(1)" dots "-X" > subs
        print "WROC" > subs
    }
    n = 0
}
FNR == 1 { if (n) flush(); file = FILENAME }
{ line[++n] = $0 }
END { if (n) flush() }
