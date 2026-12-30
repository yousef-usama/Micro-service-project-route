# Official Postgres with pending security fixes applied.
# gosu only switches user when the container starts as root. We never do, and it
# carries most of the upstream image's known vulnerabilities.
FROM postgres:18-alpine@sha256:8b91ad9fee480dd9c050dd82285299bd6922db2a7cf19afb00fdb936ec561ce5
RUN apk upgrade --no-cache && rm -f /usr/local/bin/gosu
USER 70:70
