# syntax=docker/dockerfile:1


# Готовые статические утилиты для целевой архитектуры
################################################################################
FROM wiktorbgu/mikrotik-base:static-tools AS static-tools

# Prepare final filesystem
################################################################################
FROM --platform=$BUILDPLATFORM alpine:latest AS prefinal

RUN apk add --no-cache \
      upx \
      tzdata \
  && rm -rf \
      /usr/share/zoneinfo/posix \
      /usr/share/zoneinfo/right \
  && mkdir -p \
      /tmp/build/usr/share/zoneinfo \
      /tmp/build/bin \
      /tmp/build/etc/ssl/certs \
  && cp -a /usr/share/zoneinfo/. \
      /tmp/build/usr/share/zoneinfo/

# Берём готовые бинарники и симлинки из static-tools.
# В static-tools они находятся в /bin, в итоговом образе будут в /bin.
# Забираем только реальные бинарники из static-tools.
COPY --from=static-tools \
    /bin/envsubst \
    /bin/tini \
    /bin/gonetfilter \
    /tmp/build/bin/

# Создаём ссылки самостоятельно.
RUN set -eux; \
    test -x /tmp/build/bin/envsubst; \
    test -x /tmp/build/bin/tini; \
    test -x /tmp/build/bin/gonetfilter; \
    ln -sfn gonetfilter /tmp/build/bin/iptables; \
    ln -sfn gonetfilter /tmp/build/bin/ip6tables; \
    ln -sfn gonetfilter /tmp/build/bin/nft; \
    test "$(readlink /tmp/build/bin/iptables)" = gonetfilter; \
    test "$(readlink /tmp/build/bin/ip6tables)" = gonetfilter; \
    test "$(readlink /tmp/build/bin/nft)" = gonetfilter; \
    upx --best --lzma /tmp/build/bin/envsubst; \
    upx --best --lzma /tmp/build/bin/gonetfilter

################################################################################
# Final image
################################################################################
FROM busybox:uclibc AS runtime

# Содержимое staging переносится прямо в корень.
COPY --from=prefinal /tmp/build/ /

# Создаём символьные ссылки на applets BusyBox, не затирая наши утилиты.
RUN for cmd in $(/bin/busybox --list); do \
        [ "$cmd" = "busybox" ] && continue; \
        path="/bin/$cmd"; \
        if [ -e "$path" ] && [ "$path" -ef /bin/busybox ]; then \
            rm -f "$path"; \
        fi; \
        if [ ! -e "$path" ]; then \
            /bin/busybox ln -sf /bin/busybox "$path"; \
        fi; \
    done
