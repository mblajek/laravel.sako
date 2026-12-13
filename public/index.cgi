#!/bin/sh
# Laravel SAKO: the ZAM-41 operator. A temporary CGI integration (sh + od + awk).
# The application's input: an HTTP line, two random numbers, the time, a hash of the client's
# IP address (rate limiter), the byte count N+1, the bytes of "METHOD URI\nAUTHORIZATION\nBODY"
# as decimal numbers ending with zero, and a line with an asterisk (CZYTAJ : *B).
# Output: headers unchanged, "[ NN" tokens in the body turned into UTF-8 characters.
cd "$(dirname "$0")/.." || exit 1
export LC_ALL=C
# sako creates no directories: those of the drum and the tapes from sako.ini (framework/cgi/dirs.awk)
mkdir -p storage/framework/tmp storage/logs $(awk -f framework/cgi/dirs.awk sako.ini)
t=storage/framework/tmp/req.$$
# The operator's dice: two 24-bit numbers, signed (salt; their magnitudes are a new token's
# secret) and the wall clock with the
# fraction of a second (date +%s.%N; the program keeps it as day and 1/64 s tick).
set -- $(od -An -N8 -tu4 /dev/urandom) "$(date +%s.%N)"
# The drum takes 4096 words per request, so one byte more is enough for SAKO's 413;
# the rest of a bigger body is never read, buffered or written to storage/framework/tmp.
len=${CONTENT_LENGTH:-0}
if [ "$len" -gt 4097 ]; then len=4097; fi

{
    printf '%s %s\n%s\n' "$REQUEST_METHOD" "$REQUEST_URI" "$HTTP_AUTHORIZATION"
    if [ "$len" -gt 0 ]; then head -c "$len"; fi
} | od -An -v -tu1 | awk -v r1="$1" -v r2="$2" -v tm="$3" -v ip="${REMOTE_ADDR:-}" '
    BEGIN {
        print "HTTP"; print r1 % 16777215 - 8388607; print r2 % 16777215 - 8388607; print tm
        for (h = i = 0; i < length(ip); i++) h = (h * 31 + index("0123456789abcdef.:", substr(ip, i + 1, 1))) % 4194301
        print h
    }
    { for (i = 1; i <= NF; i++) b[n++] = $i }
    END { print n + 1; for (i = 0; i < n; i++) printf "%s ", b[i]; print 0; print "*" }
' > "$t.in"

if ./application < "$t.in" > "$t.out" 2> "$t.err"; then
    awk -f framework/cgi/decode.awk "$t.out"
else
    printf 'Status: 500\nContent-Type: application/json\n\n'
    awk 'BEGIN { printf "{\"message\":\"Server Error\",\"post_mortem\":\"" }
        { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s\\n", $0 }
        END { print "\"}" }' "$t.err"
    cat "$t.err" >> storage/logs/sako.log
fi
rm -f "$t.in" "$t.out" "$t.err"
