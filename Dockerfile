# ── Stage 1: Build ─────────────────────────────────────────────────────────────
FROM debian:stretch AS builder

ENV DEBIAN_FRONTEND=noninteractive
ARG MAKE_JOBS=2

# Fix APT sources — Debian 9 (Stretch) is EOL; packages live on archive.debian.org.
# Disable Valid-Until checks so the expired Release file does not block apt.
RUN printf '%s\n' \
      'deb http://archive.debian.org/debian stretch main contrib non-free' \
      'deb http://archive.debian.org/debian-security stretch/updates main contrib non-free' \
    > /etc/apt/sources.list \
 && printf 'Acquire::Check-Valid-Until "false";\n' \
    > /etc/apt/apt.conf.d/99no-check-valid-until

# Install build dependencies.
#
# libssl1.0-dev (OpenSSL 1.0.2) is used instead of libssl-dev (OpenSSL 1.1)
# because this Bitcoin 0.10-era codebase:
#   1. configure.ac calls AC_LINK_IFELSE on RAND_egd(), removed in OpenSSL 1.1 —
#      using 1.1 causes configure to abort with "Detected LibreSSL: NOT supported".
#   2. src/ecwrapper.cpp directly accesses ECDSA_SIG->r / ->s struct members,
#      which became opaque in OpenSSL 1.1.
# Both packages are available in Debian Stretch's archive and conflict with each
# other, so only libssl1.0-dev is installed here.
RUN apt-get update && apt-get install -y --no-install-recommends \
      autoconf \
      automake \
      bsdmainutils \
      build-essential \
      ca-certificates \
      git \
      libevent-dev \
      libboost-all-dev \
      libssl1.0-dev \
      libtool \
      pkg-config \
      wget \
 && rm -rf /var/lib/apt/lists/*

# ── Build Berkeley DB 4.8 from source ──────────────────────────────────────────
# libdb4.8-dev / libdb4.8++-dev are NOT available in Debian Stretch repos
# (they were removed after Jessie). Build from the official Oracle archive.
#
# GCC >= 4.8 defines __atomic_compare_exchange as a built-in, which clashes with
# the same macro in BDB's dbinc/atomic.h.  The sed call renames BDB's copy.
# Use the project's newer GNU config scripts so BDB can detect ARM64.
WORKDIR /tmp
COPY depends/config.guess depends/config.sub /tmp/
RUN wget --no-check-certificate \
      https://download.oracle.com/berkeley-db/db-4.8.30.NC.tar.gz \
      -O db-4.8.30.NC.tar.gz \
 && echo '12edc0df75bf9abd7f82f821795bcee50f42cb2e5f76a6a281b85732798364ef  db-4.8.30.NC.tar.gz' | sha256sum -c - \
 && tar xzf db-4.8.30.NC.tar.gz \
 && cd db-4.8.30.NC \
 && cp /tmp/config.guess /tmp/config.sub dist/ \
 && sed -i 's/__atomic_compare_exchange/__atomic_compare_exchange_db/g' \
      dbinc/atomic.h \
 && cd build_unix \
 && ../dist/configure \
      --prefix=/usr/local \
      --enable-cxx \
      --disable-shared \
      --with-pic \
 && make -j"${MAKE_JOBS}" \
 && make install \
 && rm -rf /tmp/db-4.8.30.NC*

# ── Build the local Joulecoin checkout ──────────────────────────────────────────
WORKDIR /build
COPY ./ /build/joulecoin/
RUN cd joulecoin \
 && sed -E -i \
      -e 's/=\s*list_of\(([^)]+)\)\(([^)]+)\)\(([^)]+)\)\(([^)]+)\)/= {\1, \2, \3, \4}/g' \
      -e 's/=\s*list_of\(([^)]+)\)/= {\1}/g' \
      src/chainparams.cpp \
 && ./autogen.sh \
 && ./configure \
      --with-gui=no \
      --without-miniupnpc \
      --enable-wallet \
      --disable-tests \
      CPPFLAGS="-I/usr/local/include" \
      LDFLAGS="-L/usr/local/lib" \
 && make -j"${MAKE_JOBS}" \
 && strip --strip-unneeded src/joulecoind src/joulecoin-cli src/joulecoin-tx

# Sanity-check: binary runs and files exist (--version exits 1 in Bitcoin 0.10 era — use ; not &&)
RUN /build/joulecoin/src/joulecoind --version 2>&1; \
    ls -la /build/joulecoin/src/joulecoind \
            /build/joulecoin/src/joulecoin-cli \
            /build/joulecoin/src/joulecoin-tx \
 && echo "=== Build verification passed ==="

# ── Stage 2: Runtime ────────────────────────────────────────────────────────────
FROM debian:stretch

ENV DEBIAN_FRONTEND=noninteractive

RUN printf '%s\n' \
      'deb http://archive.debian.org/debian stretch main contrib non-free' \
      'deb http://archive.debian.org/debian-security stretch/updates main contrib non-free' \
    > /etc/apt/sources.list \
 && printf 'Acquire::Check-Valid-Until "false";\n' \
    > /etc/apt/apt.conf.d/99no-check-valid-until

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      gosu \
      libevent-2.0-5 \
      libssl1.0.2 \
      libboost-system1.62.0 \
      libboost-filesystem1.62.0 \
      libboost-thread1.62.0 \
      libboost-program-options1.62.0 \
      libboost-chrono1.62.0 \
 && rm -rf /var/lib/apt/lists/*

RUN useradd -m -u 1000 -s /bin/bash joulecoin

WORKDIR /opt/joulecoin

COPY --from=builder --chmod=755 /build/joulecoin/src/joulecoind  /usr/local/bin/joulecoind
COPY --from=builder --chmod=755 /build/joulecoin/src/joulecoin-cli /usr/local/bin/joulecoin-cli
COPY --from=builder --chmod=755 /build/joulecoin/src/joulecoin-tx /usr/local/bin/joulecoin-tx

COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

EXPOSE 26789 8844

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["joulecoind"]