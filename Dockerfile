# syntax=docker/dockerfile:1
#
# Image of the CS2 replay server. Build from the repository root:
#   docker build -t cs2-server .
#
# The build needs network access: Cargo fetches the dependencies. demoparser2 is vendored in
# third_party/demoparser together with its generated protobuf code, so nothing else is downloaded.

FROM rust:1.89-bookworm AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends protobuf-compiler cmake git \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY third_party third_party
COPY parser-core parser-core
COPY ios-bridge ios-bridge
COPY server server

RUN cargo build --release --locked -p server

FROM debian:bookworm-slim
RUN useradd --system --uid 10001 --home-dir /nonexistent --shell /usr/sbin/nologin cs2 \
 && mkdir /data && chown cs2 /data
COPY --from=build /src/target/release/server /usr/local/bin/server
ENV BIND_ADDR=0.0.0.0:8080 \
    DATA_DIR=/data
USER cs2
VOLUME /data
EXPOSE 8080
# No curl in the image: the binary checks itself.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["/usr/local/bin/server", "healthcheck"]
ENTRYPOINT ["/usr/local/bin/server"]
