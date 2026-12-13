# Laravel SAKO: the directories of the drum and tape files in sako.ini (database/backups for tape B,
# storage/logs for the log), one per line. sako creates no directories, and a missing one stops the
# program at start (it locks FILE.lock next to every file), so index.cgi and sakosan run
# mkdir -p $(awk -f framework/cgi/dirs.awk sako.ini) first.
/^(beben|tasma_[a-h]) *=/ {
    sub(/;.*/, ""); sub(/^[^=]*= */, ""); sub(/^[^:\/]*:/, ""); sub(/ +$/, "")
    if (sub(/\/[^\/]*$/, "")) print
}
