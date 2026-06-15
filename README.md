# ms-ex-pdf-exporter

HTTP service that converts HTML into PDF. A client `POST`s an HTML document (or
the URL of a page) to an HTTP route, the service renders it with headless Chrome
via [ChromicPDF](https://chromic-pdf.hexdocs.pm/ChromicPDF.html), and responds
with the generated PDF binary.

- **Language:** Elixir
- **Web framework:** Phoenix (API-only — no HTML views, no LiveView, no Ecto)
- **PDF engine:** ChromicPDF (headless Chrome, + Ghostscript for PDF/A)
- **OTP app / module:** `pd_pdf_exporter` / `PdPdfExporter`

## Prerequisites

ChromicPDF shells out to a real browser, so the host **must** have:

- **Chrome/Chromium** on `PATH` (required)
- **Ghostscript** (only for PDF/A output)
- **Fonts** for the glyphs you render (Latin/CJK/emoji) — otherwise non-ASCII
  text comes out as tofu (□)

These are all installed in the [`Dockerfile`](./Dockerfile). To run locally,
install them with your system package manager (e.g. `chromium`, `ghostscript`).

## Running locally

```bash
mix setup        # fetch and compile dependencies
mix phx.server   # http://localhost:4000
```

## API

### `POST /api/pdf`

Accepts a JSON body with **exactly one source** — inline HTML or a URL — plus an
optional `filename` (used for the `Content-Disposition` header). Responds with
`application/pdf`.

**From inline HTML:**

```bash
curl -X POST http://localhost:4000/api/pdf \
  -H "Content-Type: application/json" \
  -d '{"html": "<h1>Hello</h1>", "filename": "hello.pdf"}' \
  -o hello.pdf
```

**From a URL** (Chrome navigates to the page, waits for it to load, then prints):

```bash
curl -X POST http://localhost:4000/api/pdf \
  -H "Content-Type: application/json" \
  -d '{"url": "https://example.com", "filename": "page.pdf"}' \
  -o page.pdf
```

Only `http`/`https` URLs are accepted (`file://`, `data:`, etc. are rejected).

**Error responses** (JSON, from `FallbackController`):

| Status | When |
| --- | --- |
| `400` | neither `html` nor `url` provided, or an invalid/non-http URL |
| `429` | per-IP rate limit exceeded (includes a `Retry-After` header) |

### `GET /up`

Cheap liveness probe returning `{"status": "ok"}`. Does not exercise Chrome, so
it is safe to poll frequently from orchestrators.

### `GET /metrics`

Prometheus metrics (via [PromEx](https://hexdocs.pm/prom_ex)): BEAM, Phoenix,
and PDF rendering metrics. Render metrics are tagged by `source` (`html`/`url`),
e.g. `pd_pdf_exporter_chromic_pdf_print_to_pdf_duration_milliseconds`.

## Configuration

Tunables live in `config/config.exs` and can be overridden per environment.

**Chrome session pool** (`:chromic_pdf`) — this is the PDF concurrency ceiling.
Beyond `size`, requests queue (up to `checkout_timeout`) instead of spawning
unbounded browsers:

```elixir
config :pd_pdf_exporter, :chromic_pdf,
  session_pool: [
    size: System.schedulers_online(),  # parallel render slots
    timeout: 30_000,                    # per-render budget
    checkout_timeout: 10_000,           # wait for a free slot
    max_uses: 1_000                     # recycle a session to cap memory growth
  ]
```

**Rate limit** (`:rate_limit`) — per-IP budget for `POST /api/pdf`, backed by
Hammer's in-memory ETS store:

```elixir
config :pd_pdf_exporter, :rate_limit, scale_ms: :timer.minutes(1), limit: 10
```

**Environment variables:**

| Variable | Purpose |
| --- | --- |
| `PORT` | HTTP port (default `4000`) |
| `CHROME_NO_SANDBOX` | set `true` to disable Chrome's sandbox (required when running as root in a container) |
| `SECRET_KEY_BASE` | required in `:prod`; generate with `mix phx.gen.secret` |
| `PHX_SERVER` | set `true` to start the server when running a release |

## Docker

The image is built from a Mix release and bundles Chromium, Ghostscript, fonts,
and `tini`:

```bash
docker build -t ms-ex-pdf-exporter .
docker run --rm -p 4000:4000 \
  -e SECRET_KEY_BASE="$(mix phx.gen.secret)" \
  --shm-size=512m \
  ms-ex-pdf-exporter
```

> `--shm-size` is bumped because headless Chrome can crash on large pages when
> `/dev/shm` is left at Docker's 64MB default.

## Security notes

- **SSRF:** rendering a caller-supplied URL points a real browser at an
  arbitrary location. Only `http`/`https` schemes are allowed, but this does
  **not** stop requests to internal hosts (`localhost`, `169.254.169.254`,
  private ranges). If exposed to untrusted callers, add host/IP allow-listing or
  run Chrome in a network-isolated sandbox.
- A `[warning] [ChromicPDF] Unhandled exception in JS runtime` comes from the
  **rendered page's own JavaScript**, not this service — the PDF is still
  produced.

## Common commands

```bash
mix deps.get          # fetch dependencies
mix phx.server        # run the server
mix test              # run the test suite
mix format            # format code
```
