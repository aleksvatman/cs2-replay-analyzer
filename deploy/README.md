# Server deployment

The server (`server/`) and Caddy for HTTPS are started with Docker Compose. Server specification: `docs/server-doc.md`.

## What is needed

- A VPS with Linux, Docker and the Compose plugin. Memory: at least 2.5 GB with `MAX_PARALLEL_PARSES=1` (parsing one full match peaks at about 0.9 GB), about 3.5 GB with two. Measurement data: `docs/measurements.md`.
- Disk: a demo takes 60-410 MB, a result 1-4 MB; while a demo is being parsed, or with `KEEP_DEM=true`, it stays on the disk.
- A domain whose A/AAAA record points to the VPS. Ports 80 and 443 are open (Caddy gets the certificate itself; port 80 is needed to verify the domain).
- Building the image needs the network (Cargo and generating protobuf code from demoparser2) and takes several minutes.

## Start

```bash
cd deploy
cp .env.example .env
# in .env: SITE_ADDRESS (the domain) and API_TOKEN (openssl rand -hex 32)
docker compose up -d --build
docker compose ps          # server must become healthy
curl https://YOUR_DOMAIN/health
```

Checking an upload (the token is the one from `.env`):

```bash
curl -H "Authorization: Bearer $API_TOKEN" -H "Content-Type: application/octet-stream" \
     -H "X-File-Name: match.dem" --data-binary @match.dem https://YOUR_DOMAIN/matches
curl -H "Authorization: Bearer $API_TOKEN" https://YOUR_DOMAIN/matches/ID
```

## Update

```bash
git pull
cd deploy && docker compose up -d --build
```

The data is in the `data` volume and survives an update. If the server was stopped during parsing, the match is parsed at the next start (if the demo is still there).

## What is where

- `Dockerfile` (in the root): a multi-stage build; the final image is based on `debian:bookworm-slim`, the process does not run as root, the liveness check is `server healthcheck` (the image has no curl).
- `deploy/docker-compose.yml`: the server (its port is not published, only Caddy is visible) and Caddy. Container memory limit `SERVER_MEMORY_LIMIT`, 60 s to stop (a running parse has time to finish).
- `deploy/Caddyfile`: HTTPS, a request body limit of 1100 MB (slightly more than `MAX_UPLOAD_BYTES`), a body read timeout of 30 minutes.
- `deploy/.env.example`: all the variables. Each is described in `docs/server-doc.md`, sec. 12.

The sample `PROTO_COMMIT` in the `Dockerfile` pins the version of the Steam protobuf definitions the parser was tested with: otherwise the demoparser2 build takes the latest one and the result would depend on the day of the build. Change it only together with a demoparser2 update.

## Backups and security

- No backups are needed: everything can be restored from the demos. The only secret is `API_TOKEN` in `.env`; do not commit the file.
- The token is sent in a header, so use only HTTPS; do not expose the server port (8080).
- To see the logs: `docker compose logs -f server`.

## Local check without a domain

```bash
cd deploy
SITE_ADDRESS=http://localhost HTTP_PORT=18080 HTTPS_PORT=18443 API_TOKEN=$(openssl rand -hex 16) docker compose up -d --build
curl http://localhost:18080/health
docker compose down -v
```
