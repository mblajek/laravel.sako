# Laravel SAKO: make build. "K)◊INCLUDE PATH" in a kernel chapter -> the contents of that file
# (route stubs, migrations, routes/console.sako). To SAKO the line itself is just a comment. The
# path is written in KW6, so in upper case, and the file's path is the same in lower case.
/^K\)◊INCLUDE / {
    f = tolower($2)
    while ((getline line < f) > 0) print line
    close(f)
    next
}
{ print }
