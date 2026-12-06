# Laravel SAKO: make build. Migracje (fragmenty programu głównego) dostają migrator:
# każde "( )=SCH(MODEL(), FRSH)" staje się "( )=MIG(MODEL(), Mnn())", gdzie Mnn to
# wygenerowany podprogram wypisujący nazwę migracji (z wiersza po TEKST albo z nazwy
# pliku) i kropki do kolumny statusu. Dzięki temu MIG sam decyduje, czy i co wypisać:
# migrate (tylko oczekujące), migrate:fresh, migrate:status.
# Wyjście: fragment na stdout, podprogramy Mnn do pliku subs.
FNR == 1 { name = FILENAME; sub(/.*\//, "", name); sub(/\.sako$/, "", name); want = 0 }
want { name = $0; want = 0; next }
/^TEKST *$/ { want = 1; next }
/^SPACJA / { next }
/\( \)=SCH\([A-Z][A-Z0-9]*\(\), *[A-Z0-9]+\)/ {
    n++; m = sprintf("M%02d", n)
    match($0, /SCH\([A-Z][A-Z0-9]*\(\)/); model = substr($0, RSTART + 4, RLENGTH - 4)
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
    next
}
{ print }
