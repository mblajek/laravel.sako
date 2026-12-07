# Laravel SAKO: make build. The taken subroutine names for make:model: SAKO tells subroutines
# apart by their first 3 characters, so a model called Order (ORD) would clash with READ_WORDS.
# Input: the glued framework and app sources. Output: ( )=ZAJ(A, B, C) on stdout, 1 when the
# name A B C (ASCII codes of upper-case letters and digits) is a standard function of the
# language (sako.rs, crates/sako/src/ast.rs STANDARD_FUNCTIONS) or a subroutine of the build.
function code(c) { return index("0123456789", c) ? 47 + index("0123456789", c) : 64 + index("ABCDEFGHIJKLMNOPQRSTUVWXYZ", c) }
function add(name,   k) {
    k = substr(name, 1, 3)
    if (length(k) == 3 && !(k in seen)) { seen[k] = 1; keys[++n] = k }
}
BEGIN {
    split("SIN COS ASN ACS ATG ARC PWK PWS EXP MAX MIN MOD DIV SGN ABS ENT SKL SUM ILN CHR BTM ADR ELM DOL ODL SEL CCC CZD DRD DOD ODD MND DZD IKD IDK ABD ZAJ", std, " ")
    for (i in std) add(std[i])
}
/^PODPROGRAM *:/ {
    s = $0; sub(/^PODPROGRAM *: */, "", s)
    if (s ~ /=/) sub(/^[^=]*= */, "", s)
    if (match(s, /^[A-Z][A-Z0-9]*/)) add(substr(s, 1, RLENGTH))
}
END {
    print "PODPROGRAM : ZAJ(A, B, C)"
    print "CALKOWITE : ZAJ, A, B, C, T, I, R"
    print "TABLICA (" n - 1 ", 2) : T"
    for (i = 1; i <= n; i++) print code(substr(keys[i], 1, 1)) " " code(substr(keys[i], 2, 1)) " " code(substr(keys[i], 3, 1))
    print "*"
    print "R = 0"
    print "*) GDY T(I, 0) = A : 1, INACZEJ 3"
    print "1) GDY T(I, 1) = B : 2, INACZEJ 3"
    print "2) GDY T(I, 2) = C : 4, INACZEJ 3"
    print "3) POWTORZ : I=0(1)" n - 1
    print "SKOCZ DO 9"
    print "4) R = 1"
    print "9) ZAJ() = R"
    print "WROC"
}
