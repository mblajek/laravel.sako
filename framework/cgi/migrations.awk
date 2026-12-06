# Laravel SAKO: make build. Migracje (fragmenty programu głównego) dostają migrator:
# każde "( )=SCH(MODEL(), FRSH)" staje się "( )=MIG(MODEL(), Mnn())", gdzie Mnn to
# wygenerowany podprogram wypisujący nazwę migracji i kropki do kolumny statusu.
# Dzięki temu MIG sam decyduje, czy i co wypisać: migrate (tylko oczekujące),
# migrate:fresh, migrate:status. Nazwa pochodzi z baneru tuż przed wywołaniem
# ("SPACJA 2", "TEKST", nazwa); baner jest usuwany, a bez niego nazwą jest nazwa pliku.
# Pozostałe wiersze migracji (także inne TEKST i SPACJA) przechodzą bez zmian.
# Wyjście: fragment na stdout, podprogramy Mnn do pliku subs.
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
