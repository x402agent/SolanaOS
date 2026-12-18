FROM debian:bookworm-slim AS builder
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl zstd
RUN curl --fail --silent --show-error --location --retry 3 https://releases.lean-lang.org/lean4/v4.36.0/lean-4.36.0-linux.tar.zst -o /tmp/lean.tar.zst \
    && mkdir /opt/lean && tar --zstd -xf /tmp/lean.tar.zst --strip-components=1 -C /opt/lean
ENV PATH="/opt/lean/bin:${PATH}"
WORKDIR /build
COPY lean/services/ ./
RUN lake build

FROM nginx:1.28-bookworm
COPY --from=builder /build/.lake/build/bin/solanaos-control-api /usr/local/bin/
COPY deploy/solanaos-render/nginx.conf.template /etc/solanaos-preview.conf.template
COPY deploy/solanaos-render/start.sh /usr/local/bin/solanaos-preview-start
RUN chmod 755 /usr/local/bin/solanaos-preview-start
ENTRYPOINT ["/usr/local/bin/solanaos-preview-start"]
