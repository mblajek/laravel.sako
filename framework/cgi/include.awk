# Laravel SAKO: make build. "K) #INCLUDE path" in a kernel chapter -> the contents of that file
# (route stubs, migrations, routes/console.sako). To SAKO the line itself is just a comment.
/^K\) #INCLUDE / {
    f = $3
    while ((getline line < f) > 0) print line
    close(f)
    next
}
{ print }
