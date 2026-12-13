# syntax=docker/dockerfile:1
# check=skip=SecretsUsedInArgOrEnv

ARG RUBY_VERSION=3.4.13
FROM dhi.io/node:24-debian13-dev AS node
FROM dhi.io/ruby:${RUBY_VERSION}-debian13-dev AS build

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential dash git libpq-dev libvips-dev libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists/*

COPY --from=node /usr/bin/node /usr/bin/node
COPY --from=node /usr/lib/nodejs /usr/lib/nodejs
RUN ln -sf ../lib/nodejs/npm/bin/npm-cli.js /usr/bin/npm

WORKDIR /rails

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development"

COPY Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf ~/.bundle "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile --gemfile

COPY package.json package-lock.json ./
RUN npm ci

COPY . .

RUN bundle exec bootsnap precompile app/ lib/

RUN ln -sf ../lib/nodejs/npm/bin/npx-cli.js /usr/bin/npx && \
    SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile && \
    rm -rf node_modules && \
    mkdir -p tmp/cache tmp/pids tmp/sockets log storage && \
    chown -R 65532:65532 /rails /usr/local/bundle

# Distroless runtime has no package manager. Copy libpq, libvips, and the
# other shared libraries the native gems open.
RUN set -eu; \
    mkdir -p /runtime-libs; \
    queue=/tmp/lib.queue; \
    seen=/tmp/lib.seen; \
    : > "$queue"; \
    : > "$seen"; \
    enqueue() { [ -f "${1:-}" ] && echo "$1" >> "$queue"; }; \
    find /usr/lib -type f \( -name 'libvips.so.*' -o -name 'libpq.so.*' \) | while read -r f; do enqueue "$f"; done; \
    moddir=$(find /usr/lib -type d -name 'vips-modules-*' | head -n 1 || true); \
    if [ -n "$moddir" ]; then \
      mkdir -p "/runtime-libs/$(basename "$moddir")"; \
      cp -a "$moddir"/. "/runtime-libs/$(basename "$moddir")/"; \
      find "$moddir" -type f -name '*.so' | while read -r f; do enqueue "$f"; done; \
    fi; \
    find "$BUNDLE_PATH" -type f \( -name '*.so' -o -name 'thrust' \) | while read -r f; do \
      ldd "$f" 2>/dev/null | awk '/=> \// {print $3} /^\t\// {print $1}' | while read -r dep; do enqueue "$dep"; done; \
    done; \
    while [ -s "$queue" ]; do \
      src=$(head -n 1 "$queue"); \
      tail -n +2 "$queue" > "$queue.next"; \
      mv "$queue.next" "$queue"; \
      base=$(basename "$src"); \
      grep -qx "$base" "$seen" && continue; \
      echo "$base" >> "$seen"; \
      case "$base" in \
        libc.so.*|libm.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libresolv.so.*|libcrypt.so.*|libgcc_s.so.*|libstdc++.so.*|libssl.so.*|libcrypto.so.*|libyaml*|libffi.so.*|libgmp.so.*|libjemalloc.so.*|libz.so.*|ld-linux*) continue ;; \
      esac; \
      soname=$(readelf -d "$src" 2>/dev/null | awk '/SONAME/ {gsub(/[\[\]]/, "", $5); print $5; exit}'); \
      cp -aL "$src" "/runtime-libs/${soname:-$base}"; \
      ldd "$src" 2>/dev/null | awk '/=> \// {print $3} /^\t\// {print $1}' | while read -r dep; do enqueue "$dep"; done; \
    done

# skylight runs `ldd --version` through /bin/sh at require time, distroless has neither
RUN printf '%s\n' '#!/bin/sh' 'echo "ldd (Debian GLIBC 2.41) 2.41"' > /usr/local/bin/ldd \
    && chmod 755 /usr/local/bin/ldd

# Rails loads TZInfo at boot. The distroless runtime has no zoneinfo.
RUN apt-get update -qq && \
    DEBIAN_FRONTEND=noninteractive apt-get install --no-install-recommends -y tzdata && \
    rm -rf /var/lib/apt/lists/*

FROM dhi.io/ruby:${RUBY_VERSION}-debian13

WORKDIR /rails

ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    LD_LIBRARY_PATH="/usr/local/lib"

COPY --from=build /usr/bin/dash /bin/sh
COPY --from=build /usr/local/bin/ldd /usr/bin/ldd
COPY --from=build /usr/share/zoneinfo /usr/share/zoneinfo
COPY --from=build /runtime-libs/ /usr/local/lib/
COPY --from=build --chown=65532:65532 /usr/local/bundle /usr/local/bundle
COPY --from=build --chown=65532:65532 /rails /rails

USER 65532:65532

ENTRYPOINT ["ruby", "/rails/bin/docker-entrypoint"]
EXPOSE 80
HEALTHCHECK --interval=10s --timeout=5s --start-period=120s --retries=3 \
    CMD ["ruby", "-rnet/http", "-e", "exit Net::HTTP.get_response(URI('http://localhost/up')).is_a?(Net::HTTPSuccess)"]
CMD ["ruby", "/rails/bin/thrust", "ruby", "/rails/bin/rails", "server"]
