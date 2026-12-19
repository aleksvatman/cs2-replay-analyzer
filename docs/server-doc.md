# Axum server: specification

The server accepts a `.dem` file, parses it with the `parser-core` library and gives the app ready compact JSON. It is a thin wrapper: all the parsing logic lives in `parser-core`. General project plan: `docs/archive/plan.md`, JSON format: `docs/format.md`, parser specification: `docs/parser-doc.md`.

## 1. Goal and limits of the first version

The server is needed so that the iPad does not parse demos itself: the app uploads a file, waits for the end of the parsing and downloads the JSON. The app can get the same JSON locally through `ios-bridge`, so the format on the server and on the device is the same.

The first version includes: uploading a demo, a parsing queue with progress, storing the results on disk, serving the list of matches, the status and the JSON, deleting a match, authorization with a simple token, Docker and deployment to a VPS.

It does not include: user accounts and separation of data between users (one token for everything), a database, a web interface, streaming in parts, a cluster of several servers.

## 2. Rule: the parser is not changed

Work on the server must not change `parser-core/` (code, tests, the crate's `Cargo.toml`), the references in `samples/`, `docs/format.md` and `docs/measurements.md`. The server uses only the public API of `parser-core`: `parse_file`, `parse_bytes`, `to_json`, `write_json`, `parse_file_to_json`, `Progress`, `Stage`, `ParseError`.

If a parser change is needed after all (for example, cancelling the parsing or a progress hook inside a pass), it is not made on one's own: first what to change and why is described to the owner, and a confirmation is awaited. Every server stage checks before a commit that `git diff --stat main -- parser-core samples docs/format.md docs/measurements.md` is empty.

## 3. Stack

Rust (stable), a single Cargo workspace with `parser-core`. Server dependencies: `axum`, `tokio`, `tower-http` (limits, compression, tracing), `uuid`, `serde`, `serde_json`, `tracing` and `tracing-subscriber`, `sha2`, `flate2`, `parser-core`. For tests: `tower`, `http-body-util`, `tempfile`.

## 4. Structure of the `server/` crate

- `Cargo.toml`, the dependencies above; the workspace root joins `parser-core`, `server`, later `ios-bridge`.
- `src/main.rs`, start, route assembly, shared state, shutdown.
- `src/config.rs`, configuration from environment variables.
- `src/state.rs`, shared state: storage, queue, config.
- `src/error.rs`, the error type and a single response format.
- `src/api/upload.rs`, accepting a file, creating a job, returning the id.
- `src/api/matches.rs`, list, status, serving JSON, deletion.
- `src/api/health.rs`, liveness check.
- `src/jobs.rs`, parsing queue, semaphore, running `parse` in `spawn_blocking`, statuses and progress.
- `src/storage.rs`, files on disk, atomic writes, recovery at start, cleanup.
- `tests/`, integration tests.
- `Dockerfile`, `.dockerignore`.

## 5. API of the first version

| Method and path | Purpose |
|---|---|
| `POST /matches` | upload a demo (request body: the bytes of the file), response `202` with the `id` and the status |
| `GET /matches` | list of matches: id, status, map, upload date, size |
| `GET /matches/{id}` | status, stage and percentage of the parsing, error, short summary (map, score, number of rounds, `schemaVersion`) |
| `GET /matches/{id}/data` | the full JSON (only for the status `done`, otherwise `409`) |
| `POST /matches/{id}/reparse` | parse a stored demo again (needs `KEEP_DEM=true`), response `202` |
| `DELETE /matches/{id}` | delete a match and its files |
| `GET /health` | `200 ok`, without authorization |

Errors are always JSON like `{"error": {"code": "…", "message": "…"}}`. Codes: `400` bad request (including an interrupted upload), `401` no token or a wrong one, `404` no such match, `408` the client stopped sending data, `409` the data is not ready yet, `413` the file is over the limit, `429` too many requests or simultaneous uploads (with `Retry-After`), `507` the server already has `MAX_MATCHES` matches, `415` wrong content type, `422` not a CS2 demo or the parsing failed, `503` the queue is full.

The upload takes a "raw" body: the `Content-Type` header is either `application/octet-stream`, or `application/x-www-form-urlencoded` (which `curl --data-binary` sets by default), or missing; `multipart`, JSON and text get `415` with a hint to send the file as a raw body. The type does not decide security: the body is not parsed, the signature and the size are checked, and the protection from foreign requests is the token (stage 6). Example: `curl -H "Content-Type: application/octet-stream" -H "X-File-Name: match.dem" --data-binary @match.dem localhost:8080/matches` . The optional `X-File-Name` header is stored in `meta.json` for reference. A new match: `202`; if such a demo already exists (by SHA-256, except matches in `failed`), `200` with the id of the existing match. Compressed demos (gzip) are not accepted in the first version: an extra unpacker is not needed.

## 6. Jobs and statuses

Statuses: `queued` → `parsing` → `done` or `failed`. In `parsing` a match has a `stage` (from the parser's `Stage`: Events, Players, Grenades, Assemble, Done) and a `percent` (0-100, monotonic).

Parsing is CPU-heavy, so it runs through `tokio::task::spawn_blocking`; the `Progress` callback updates the job state in the shared state. The app learns about the progress by polling `GET /matches/{id}` (once every 1-2 s). SSE and WebSocket are not needed in the first version.

A `ParseError` or a panic (the parser catches it itself with `catch_unwind`) moves the job to `failed` with the text of the reason; the server does not crash. The server is not built with `panic = "abort"`.

## 7. Load limits

By `docs/measurements.md` one parsing of a full match takes about 9 s on an M1 Pro and about 0.9 GB of RSS (footprint 350-370 MB). So the number of simultaneous parsings is limited by a semaphore (`MAX_PARALLEL_PARSES`, 1 or 2 by default). The other jobs wait in the queue with the status `queued`. If the queue is longer than the limit (`MAX_QUEUE`), a new upload gets `503` with the `Retry-After` header. By the measurements of stage 7 one parsing of a full match gives a peak of about 0.85 GB, two about 1.7 GB, three about 2.5 GB (the RSS peak includes the mapped demo file). On a VPS plan at least 2 GB with `MAX_PARALLEL_PARSES=1` and at least 3 GB with 2.

## 8. Uploading large files

Demos weigh hundreds of megabytes (a full match is 410 MB), so:

- the request body is streamed to disk in portions, the file is never held in memory whole;
- the size is limited (`MAX_UPLOAD_BYTES`, 1 GiB by default); `Content-Length` is checked at once, the actual size is controlled while reading;
- before queueing, the signature `PBDEMS2\0` in the first bytes is checked, anything that is not a demo is rejected with `422`;
- on a connection break and on any error the partially written file is deleted;
- writing goes to a temporary file which is renamed atomically, so as not to leave a half-written demo;
- a timeout for an inactive connection, so that a slow client does not hold descriptors forever;
- the file name from the client is not used for the path (protection from `../`); the name is stored only as metadata.

## 9. Storage

The `DATA_DIR` directory, inside `<id>/`:

- `match.dem`, the source demo (depending on the setting, deleted after a successful parsing);
- `match.json.gz`, the parsing result, compressed;
- `meta.json`, status, error, upload and parsing time, size, SHA-256 of the demo, map, `schemaVersion`, short summary.

Writes are atomic (a temporary file and `rename`). At start the server scans `DATA_DIR` and restores the list of matches; jobs left in `queued` or `parsing` after a restart are queued again if the `.dem` is still there, otherwise they are marked `failed`.

Deduplication: by the SHA-256 of the demo. Uploading the same demo again returns the existing match (`200` with the same `id`) and does not create a copy. Storage policy: `RETENTION_DAYS` deletes old matches with a background task; separately, only the JSON can be kept and the `.dem` deleted to save disk space.

## 10. Serving JSON

The JSON is already stored compressed (`match.json.gz`, a full match is 19.2 MB unpacked and 3.3 MB compressed). A client with `Accept-Encoding: gzip` gets the file as it is with `Content-Encoding: gzip`, for the others it is unpacked on the fly. The headers `ETag` (SHA-256 of the result) and `Cache-Control` let the app avoid downloading again. The response is large, so it is not assembled in memory whole but streamed from the file.

`schemaVersion` gets into the summary. When the parser is updated and the schema version changes, old results stay valid for old clients, and a new parsing is started with `POST /matches/{id}/reparse` (if the `.dem` is still there).

## 11. Security

- A token in the header `Authorization: Bearer …`, the value from `API_TOKEN`; without it the server does not start on a public address (with an explicit flag it can be started without a token only on localhost for development). The token is compared in constant time.
- `GET /health` without authorization.
- Limits: upload size, number of simultaneous uploads, number of matches on disk (`MAX_MATCHES`), request rate (rate limit per IP, if possible).
- Only HTTPS outside (terminated by a reverse proxy, see deployment: Caddy in `deploy/`).
- User data is not written to the logs: only the match id, sizes, stages, time.

## 12. Configuration

Environment variables, all with safe defaults:

| Variable | Purpose | Default |
|---|---|---|
| `BIND_ADDR` | address and port | `127.0.0.1:8080` |
| `DATA_DIR` | data directory | `./data` |
| `API_TOKEN` | authorization token, at least 16 characters (`openssl rand -hex 32`) | mandatory when not on localhost |
| `MAX_UPLOAD_BYTES` | upload limit | 1 GiB |
| `MAX_PARALLEL_PARSES` | parallel parsings | 1 |
| `MAX_QUEUE` | queue length | 8 |
| `MAX_MATCHES` | matches on disk (when full, an upload gets `507`, even a repeat of a known demo: the check comes before the body is read) | 200 |
| `MAX_UPLOADS` | uploads accepted at the same time | 4 |
| `RATE_LIMIT_PER_MINUTE` | requests a minute with the token, in total (0 = no limit) | 600 |
| `RETENTION_DAYS` | retention period (0 = forever) | 0 |
| `KEEP_DEM` | keep the `.dem` after the parsing | `false` |
| `RUST_LOG` | log level | `info` |

## 13. Observability and shutdown

- Logs through `tracing`: match id, stage, length of every stage, result size, errors.
- Graceful shutdown on SIGTERM: stop accepting new uploads, let the running parsing finish within the timeout, the rest is restored from `DATA_DIR` at the next start.
- Metrics (number of matches, queue, parsing time) are only in the logs for now.

## 14. Testing

Integration tests through `tower::ServiceExt` without a real network, on a temporary `DATA_DIR`; tests on demos are skipped if there is no `samples/test_demo.dem` (as in `parser-core`):

- uploading the short demo, polling the status until `done`, `GET /data` matches the reference `samples/test_demo.expected.json.gz` after unpacking;
- a junk file and an empty body give `422` and leave no files;
- exceeding the limit gives `413`, the partial file is deleted;
- `401` without a token, `401` with a wrong one;
- `GET /data` before it is ready `409`; an unknown id `404`;
- uploading the same demo again returns the same `id`;
- a restart (a new state on the same `DATA_DIR`) restores the list and the ready matches;
- a full queue gives `503`;
- `DELETE` removes the files.

Manual checks: a full match of 410 MB with `curl`, the server memory under 2-3 parallel uploads.

## 15. Deployment

- A multi-stage `Dockerfile`: a release build in a Rust image, running in a minimal image; the binary does not run as root; a volume for `DATA_DIR`.
- A VPS with at least 2 GB of memory (better 4), a disk with room for demos (hundreds of MB per match if the `.dem` is kept).
- HTTPS through a reverse proxy (Caddy or nginx), the proxy's request body limit agrees with `MAX_UPLOAD_BYTES`, the timeouts are long enough for a slow upload.
- Liveness check: `GET /health`; the container restarts after a crash.
- No backups are needed: the data can be restored from the demos; only `API_TOKEN` in the environment matters.

## 16. Risks

- Memory: parallel parsings add up; keep the semaphore and the container limit.
- Disk: demos are large; `KEEP_DEM=false`, a retention period and the `MAX_MATCHES` limit are needed.
- The demo format changes after game updates: an update of `demoparser2` may bring a new event format (as with the strings in `round_end`); old matches need parsing again, so the `.dem` is worth keeping while the space is not needed.
- Overtime and pauses are not checked by the parser (see `docs/summary.md`): the server must serve such matches as they are and not crash on a parser error.
- A slow upload over a mobile network: resuming or repeating is needed on the app's side; a resumable upload (in parts) is not in the first version.
- There is no CI with a demo: the server's integration tests on a demo are run locally.

## 17. Server development stages

Every stage: a separate branch from a fresh `main`, a PR after a confirmation, `docs/summary.md` is updated before the `push`, `parser-core` is not changed (the rule from section 2).

1. **Skeleton** (done). The `server` crate in the workspace, configuration from the environment, `GET /health`, an error type with a single format, logging, graceful shutdown. The dependency on `parser-core` is added in stage 4, when the parsing appears. Start: `cargo run -p server`, tests: `cargo test -p server`.
2. **Storage** (done). `storage.rs`: the match directory, `meta.json`, atomic writes (a temporary file, `fsync`, `rename`), the id as UUID v4 (any other string is rejected before a path is built), scanning at start (`recover`: extra `.tmp` files are deleted, `queued`/`parsing` with a stored demo go back to `queued`, without a demo they become `failed`). The methods are synchronous; call them from handlers inside `spawn_blocking` when large files are touched. The parsing progress is not written to `meta.json`.
3. **Upload** (done). `POST /matches`: streaming to disk, a size limit (by `Content-Length` and while reading), a signature check in the first 8 bytes, an idle timeout of 30 s, deduplication by SHA-256 under a shared lock, cleaning the directory on any error and on a connection break. A match is created with the status `queued`; stage 4 puts it into the parsing queue. Unfinished uploads (a directory without `meta.json`) are deleted by `recover` at start. Measurement: a demo of 410 MB is accepted in 1.6 s, the memory of the server process is not above 9 MB.
4. **Parsing queue** (done). `jobs.rs`: a semaphore for `MAX_PARALLEL_PARSES`, the limit "running + waiting" = `MAX_PARALLEL_PARSES + MAX_QUEUE` (above it `503` with `Retry-After`, checked before the body is read and once more when queueing), parsing in `spawn_blocking` (a panic or an error moves the match to `failed`, the server lives), the stage and the percentage from the `parser-core` callback are kept in memory (`Jobs::live`), the result is written to `match.json.gz` as a stream through gzip (a temporary file and `rename`), the `.dem` is deleted after the parsing unless `KEEP_DEM` is set. At start, matches interrupted by a restart go back to the queue (`resume`, the queue limit does not apply to them). The parsing function can be replaced (`Runner`), so the queue is tested without the heavy parser. Measurement (release, M1 Pro): a full match of 410 MB is parsed in 11.8 s, about 9 s of it is the parser itself, the rest is compression; the memory peak of the server process is about 870 MB; a second demo waited in the queue and was parsed after the first.
5. **Serving** (done). `GET /matches` (an array of rows, new ones first: id, status, map, upload time, size, name, number of rounds, score), `GET /matches/{id}` (the same plus `stage`, `percent`, `parsedAt`, `schemaVersion`, `error`; the stage and percentage of a running parsing come from `Jobs::live`), `GET /matches/{id}/data` (before it is ready and for `failed` `409 not_ready`), `DELETE /matches/{id}` (`204`; while the match is in the status `parsing`, `409 conflict`; one waiting in the queue can be deleted, the job will skip it). The score is `[a, b]`: `a` is the team that started as T; it is counted during the parsing by the players of the first round (teams swap at half-time) and stored in `meta.json` (`rounds`, `score`). The data: a client with `Accept-Encoding: gzip` (taking `q=0` and `*` into account) gets the file `match.json.gz` as it is with `Content-Encoding: gzip` and `Content-Length`; for the others it is unpacked on the fly (a stream from a blocking task through a channel, the file is not held in memory whole). `ETag` = a prefix of the demo's SHA-256, the parsing time, the file size and the suffix `-gzip` for the compressed variant; `If-None-Match` gives `304`; `Cache-Control: private, no-cache`, `Vary: Accept-Encoding`. Measurement (release): a full match, 19.7 MB of JSON served in 0.04 s, the gzip and unpacked variants match, the score 11:13 agreed with the parser's check.
6. **Security** (done). Token: with `API_TOKEN` all the routes except `GET /health` require `Authorization: Bearer …` (the scheme is case-insensitive), the check comes before the upload body is read (`401` with `WWW-Authenticate`); tokens are compared in constant time (through the SHA-256 of both values, so the length of the real token does not leak); the server does not accept a token shorter than 16 characters and does not start without a token on a non-loopback address; the token value gets neither into the logs (checked with `RUST_LOG=debug`) nor into configuration error messages. Limits: `MAX_UPLOADS` simultaneous uploads (`429`), `MAX_MATCHES` matches (`507`), a common rate limit per token (a bucket: a burst of 10 s, that is `RATE_LIMIT_PER_MINUTE / 6`, at least 5; `429` with `Retry-After`). Requests without a valid token do not count in the rate limit, so strangers cannot use up the owner's limit. There is one limit for all because there is one token; behind a reverse proxy all the requests come from one address, so no per-IP limit was made. Left for the deployment stage: HTTPS and the body limit on the proxy.
7. **Tests and measurements** (done). The tests from section 14 are covered: added are a server restart (`tests/restart.rs`: interrupted matches are parsed, lost ones are `failed`, upload leftovers are deleted, a repeated start changes nothing, the logic is moved to `AppState::recover_and_resume`) and serving the result of a real demo over HTTP (the compressed and unpacked versions match the parser's reference). The load script `server/scripts/load-test.sh PARALLEL DEMO...`. The measurements (written to `docs/measurements.md` with the owner's consent): three full matches are uploaded at the same time in 2-3 s with the server memory at tens of megabytes; parsing costs about 0.8 GB per parallel parsing, the peak is 853 MB / 1.7 GB / 2.5 GB with 1 / 2 / 3 parallel parsings, the total time 39 / 26 / 16 s.
8. **Operation** (done). Cleanup by the retention period (`retention.rs`): with `RETENTION_DAYS > 0` a background task at start and then once an hour deletes matches in the statuses `done` and `failed` older than the period; the period is counted from the later of the upload time and the last parsing; matches in the queue and being parsed are not touched; during the cleanup the shared lock is held, so that an upload does not find a duplicate that is about to be deleted. `POST /matches/{id}/reparse`: only for `done` and `failed` and only if the `.dem` is stored (`KEEP_DEM=true`), otherwise `409` with a hint; a full queue gives `503`, and the match stays as it was; a repeated call while the match is in the queue or being parsed gives `409`. A failed repeated parsing does not destroy the previous result: the match stays `done`, `error` gets "the last re-parse failed: …" (the next successful parsing clears it). While a repeated parsing is running, `GET /data` answers `409`. The field `schemaVersion` is added to the list and to the status, so that a client can see matches with the old format and ask to parse them again. The `MAX_MATCHES` limit and the recovery after a restart were made in stages 6 and 2.
9. **Deployment** (done). `Dockerfile` in the root (built in `rust:1.89-bookworm`, run in `debian:bookworm-slim`, not as root, volume `/data`, the image is 107 MB), `deploy/docker-compose.yml` (the server without a published port and Caddy with HTTPS; `mem_limit`, `stop_grace_period: 60s`), `deploy/Caddyfile` (body limit 1100 MB, body read timeout 30 min), `deploy/.env.example`, instructions in `deploy/README.md`. The liveness check is the subcommand `server healthcheck` (GET `/health` over bare TCP; the image has no curl; 4 tests). Two peculiarities of the build: (1) the demoparser2 build script clones the *current* Steam protobuf definitions (GameTracking-CS2) at every build, so the result would depend on the day of the build; before the build the `Dockerfile` puts the commit `PROTO_COMMIT` in place (the one the parser was checked with), and the script sees an occupied directory and does not overwrite it; (2) the build needs the network, `protoc`, `cmake` and `git`. Checked on Docker Desktop (locally, Caddy over HTTP on `localhost`): the image builds, the container becomes healthy, `/health` is open, `401` without a token, `200` with it; a full match (410 MB) is uploaded through Caddy in 4.4 s and parsed (24 rounds, score 11:13), the container memory after the parsing is 215 MiB; `docker stop` during the parsing of the short demo took 2.1 s: the server gets SIGTERM, the parsing in `spawn_blocking` runs to its end, after a start the match is `done`; the data in the volume survives a restart. Not checked: a real VPS, getting a Let's Encrypt certificate (a domain is needed), work over a real mobile network, stopping by SIGKILL when `stop_grace_period` runs out (the `recover` logic is checked by tests and by a manual check in stage 2).

Further, after the first version: resumable uploads, SSE for progress, several tokens, metrics for monitoring.
