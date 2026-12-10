# Laravel SAKO: make build. Every model with a table (TABELA=N, N >= 1) in framework/models and
# app/Models -> a call of the row format v3 upgrade for its table (UVT = V3_TABLE in
# framework/upgrade.sako), included by migrate (chapter 2) and run on a drum with v2 rows.
/^PODPROGRAM : [A-Z0-9]+\(K\)$/ { name = $3; sub(/\(K\)$/, "", name); next }
/TABELA=[0-9]+/ {
    match($0, /TABELA=[0-9]+/)
    t = substr($0, RSTART + 7, RLENGTH - 7) + 0
    if (t > 0 && name != "") m[++n] = name
    name = ""
}
END {
    print "K) WYGENEROWANE PRZEZ FRAMEWORK/CGI/MODELS.AWK: MODELE Z TABELA, PRZEJSCIE NA WIERSZE V3"
    if (n == 0) exit
    printf "CALKOWITE :"
    for (i = 1; i <= n; i++) printf "%s %s()", (i > 1 ? "," : ""), m[i]
    print ""
    for (i = 1; i <= n; i++) print "( )=UVT(" m[i] "())"
}
