# pd-pdf-exporter

## Purpose
HTTP service that converts HTML into PDF. A client `POST`s an HTML
document (and optional rendering options) to an HTTP route, the service renders
it with headless Chrome via **ChromicPDF**, and responds with the generated PDF
binary.

## Stack
- **Language:** Elixir
- **Web framework:** Phoenix (API-only — no HTML views, no LiveView, no Ecto)
- **PDF engine:** [ChromicPDF](https://chromic-pdf.hexdocs.pm/ChromicPDF.html) — HTML→PDF/PDF-A renderer backed by headless Chrome (+ Ghostscript for PDF/A)
- **Tooling:** Always use **Context7** when reading or editing files in this repo to fetch up-to-date Phoenix and ChromicPDF documentation.

## Runtime prerequisites
ChromicPDF shells out to a real browser, so the host (and any container image)
**must** have Chrome/Chromium installed and on `PATH`. For PDF/A output,
Ghostscript must also be installed. Text fonts (Latin/CJK/emoji) must be present
or non-ASCII glyphs render as tofu (□).

The release `Dockerfile` (generated via `mix phx.gen.release --docker`) installs
all of this in the runner stage — `chromium`, `ghostscript`, the `fonts-noto-*`
families, and `tini` (an init process to reap the child processes Chrome leaves
behind). It sets `CHROME_NO_SANDBOX=true` because the container runs as the
unprivileged `nobody` user.

> **Container gotcha — `/dev/shm`:** headless Chrome can crash on large pages
> when `/dev/shm` is small (Docker defaults to 64MB). Run with a larger
> `--shm-size`, mount `/dev/shm`, or add `--disable-dev-shm-usage` to
> ChromicPDF's `chrome_args`.

## Deployment / health check
`GET /up` is a cheap liveness probe (`PdPdfExporterWeb.HealthController`) that
returns `{"status": "ok"}` without exercising Chrome — safe to poll frequently
from Kubernetes/ECS/Render. A Mix release boots via `/app/bin/server`
(`PHX_SERVER=true`); `SECRET_KEY_BASE` is required in `:prod`.

## Observability (PromEx / Prometheus)
Metrics are exposed at `GET /metrics` in Prometheus format via `PromEx.Plug`
(mounted in the endpoint, before `Plug.Telemetry`). `PdPdfExporter.PromEx`
(started first in the supervision tree, so it catches init events) loads the
Application/Beam/Phoenix plugins plus a custom one:

- `PdPdfExporter.PromEx.Plugins.ChromicPdf` turns ChromicPDF's
  `[:chromic_pdf, :print_to_pdf, :start|:stop|:exception]` telemetry into render
  duration/count/error metrics, tagged by `source` (`"html"` / `"url"`).
- The `source` tag is supplied per render through the `:telemetry_metadata`
  option in `PdPdfExporter.Pdf` — add metadata there to gain new tags.

Grafana dashboards for the bundled plugins are listed in `dashboards/0`.

## Scaffolding the app
Generate as an API-only Phoenix app (no front-end, no database):

```bash
mix phx.new pd_pdf_exporter --app pd_pdf_exporter --no-html --no-assets --no-live --no-dashboard --no-mailer --no-gettext --no-ecto
```

Add ChromicPDF to `mix.exs` deps:

```elixir
{:chromic_pdf, "~> 1.17"}
```

## Architecture

### 1. ChromicPDF in the supervision tree
Start ChromicPDF in `lib/pd_pdf_exporter/application.ex` so the Chrome process
pool boots with the app. Pass it the pool options from config rather than
starting it bare, so concurrency and timeouts are tunable per environment:

```elixir
children = [
  PdPdfExporterWeb.Endpoint,
  {ChromicPDF, Application.get_env(:pd_pdf_exporter, :chromic_pdf, [])}
]

Supervisor.start_link(children, strategy: :one_for_one, name: PdPdfExporter.Supervisor)
```

**Concurrency.** The `session_pool` config in `config/config.exs` controls how
many Chrome sessions render in parallel — that is the service's PDF concurrency
ceiling. Beyond `size`, requests queue (up to `checkout_timeout`) instead of
spawning unbounded browsers:

```elixir
config :pd_pdf_exporter, :chromic_pdf,
  session_pool: [
    size: System.schedulers_online(),  # parallel render slots
    timeout: 30_000,                    # per-render budget (URLs are slower than inline HTML)
    checkout_timeout: 10_000,           # how long a request waits for a free slot
    max_uses: 1_000                     # recycle a session to cap Chrome memory growth
  ]
```

In containers running as root, Chrome's sandbox usually has to be disabled —
set `CHROME_NO_SANDBOX=true` (wired in `config/runtime.exs` to deep-merge
`no_sandbox: true` into the config above).

### 2. Router — API pipeline
In `lib/pd_pdf_exporter_web/router.ex`, expose the export route under the `:api`
pipeline:

```elixir
pipeline :api do
  plug :accepts, ["json"]
end

scope "/api", PdPdfExporterWeb do
  pipe_through :api

  post "/pdf", PdfController, :create
end
```

### 3. Controller — render and return the binary
`POST /api/pdf` accepts **one of two mutually exclusive sources** in the JSON
body, plus an optional `"filename"`:

- `{"html": "<h1>..</h1>"}` — inline HTML rendered as an in-memory source (no
  temp files, no network fetch from Chrome). Goes through
  `PdPdfExporter.Pdf.render_html/2`.
- `{"url": "https://.."}` — Chrome navigates to the page, waits for it to load
  (JS + assets), then prints. Goes through `PdPdfExporter.Pdf.render_url/1`.

> **Not a bug:** `[warning] [ChromicPDF] Unhandled exception in JS runtime`
> originates from the **rendered page's own JavaScript**, not from this service.
> Chrome surfaces the target page's console exceptions and ChromicPDF logs them;
> the PDF is still produced normally. There is nothing to fix on our side for a
> broken third-party page.

The controller stays thin — it picks the source by pattern-matching the params,
calls the context, and streams the decoded binary back as `application/pdf`.
Error tuples are translated to JSON by `PdPdfExporterWeb.FallbackController`
(`400` for a missing source or an invalid URL).

> **Security — SSRF:** rendering a caller-supplied URL points a real browser at
> an arbitrary location. `render_url/1` rejects every scheme except `http`/
> `https` (so `file://`, `data:`, `ftp://` are blocked). This still does **not**
> stop requests to internal hosts (`http://169.254.169.254`, `localhost`,
> private ranges) — if this service is exposed to untrusted callers, add
> host/IP allow-listing or run Chrome in a network-isolated sandbox before
> trusting the `url` source.

For page size, headers, and footers, prefer the Template API
(`ChromicPDF.Template.source_and_options/1`) over hand-rolled options:

```elixir
[content: html, size: :a4, header: header_html, footer: footer_html]
|> ChromicPDF.Template.source_and_options()
|> ChromicPDF.print_to_pdf()
```

> **Gotcha:** `ChromicPDF.print_to_pdf/2` returns the PDF **Base64-encoded**
> when no `output:` path is given (it mirrors Chrome's DevTools protocol).
> Decode with `Base.decode64!/1` before streaming the bytes to the HTTP
> response, otherwise clients receive a text blob instead of a PDF. This is
> handled centrally in `PdPdfExporter.Pdf.render_html/2`.

## Conventions
- The workspace-wide TypeScript rules in `../CLAUDE.md` do **not** apply here;
  this is an Elixir repo. Follow Elixir/Phoenix idioms instead.
- Module names use the `PdPdfExporter` / `PdPdfExporterWeb` namespaces.
- Naming stays intention-revealing (no single-letter or filler names), per the
  workspace's Clean Code expectations.
- Validate request input and return a JSON error (not a 500) when `html` is
  missing or malformed — wire a `FallbackController` or pattern-match clauses
  for the error path.
- Keep controllers thin; if PDF assembly grows (headers/footers, PDF/A,
  concatenation), move it into a `PdPdfExporter.Pdf` context module.

## Useful references
- ChromicPDF docs: https://chromic-pdf.hexdocs.pm/ChromicPDF.html
- `ChromicPDF.print_to_pdf/2` — render a source to a PDF binary
- `ChromicPDF.Template` — page size, header/footer helpers
- Phoenix JSON & APIs guide: https://hexdocs.pm/phoenix/json_and_apis.html

## Common commands
```bash
mix deps.get          # fetch dependencies
mix phx.server        # run the server (default http://localhost:4000)
mix test              # run the test suite
mix format            # format code
```
