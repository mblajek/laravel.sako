# Laravel SAKO: Apache + the sako.rs interpreter.
FROM rust:1-trixie AS sako
ARG SAKO_REPO=https://github.com/mblajek/sako.rs.git
# sako.rs from a released tag that passed make test with this repository. 1.1.x stays
# backward compatible with 1.0.0 and 1.2.0 breaks compatibility: bump within 1.0-1.1, after make test.
# 1.1.0 checks every source with --rygor Z:KW6 (the whole assembled build, so the awk generators too)
# and the console with --konsola Kw6: this repository's code, input and output are all KW6.
ARG SAKO_REF=v1.1.0
RUN git clone --depth 1 --branch "$SAKO_REF" "$SAKO_REPO" /src \
 && cd /src && cargo build --release -p sako-cli

FROM httpd:2.4
RUN apt-get update \
 && apt-get install -y --no-install-recommends make \
 && rm -rf /var/lib/apt/lists/*
COPY --from=sako /src/target/release/sako /usr/local/bin/sako
COPY docker/apache.conf /usr/local/apache2/conf/extra/laravel.conf
RUN echo 'Include conf/extra/laravel.conf' >> /usr/local/apache2/conf/httpd.conf
COPY docker/entrypoint.sh /usr/local/bin/laravel-entrypoint
WORKDIR /var/www/laravel
ENTRYPOINT ["laravel-entrypoint"]
