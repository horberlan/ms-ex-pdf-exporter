# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :pd_pdf_exporter,
  generators: [timestamp_type: :utc_datetime]

# ChromicPDF / headless-Chrome pool.
#
# `size` is how many Chrome sessions render in parallel — the service's PDF
# concurrency ceiling. Beyond `size`, requests queue (up to `checkout_timeout`)
# instead of spawning unbounded browsers. `timeout` is the per-render budget,
# raised from the 5s default because navigating real URLs (JS + assets) is
# slower than rendering inline HTML. `max_uses` recycles a session periodically
# to cap Chrome's memory growth.
config :pd_pdf_exporter, :chromic_pdf,
  session_pool: [
    size: System.schedulers_online(),
    timeout: 30_000,
    checkout_timeout: 10_000,
    max_uses: 1_000
  ]

# Rate limit for POST /api/pdf, keyed per caller IP. Rendering is expensive, so
# this sheds load (HTTP 429) before the Chrome pool's queue saturates.
config :pd_pdf_exporter, :rate_limit,
  scale_ms: :timer.minutes(1),
  limit: 10

# Configure the endpoint
config :pd_pdf_exporter, PdPdfExporterWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: PdPdfExporterWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: PdPdfExporter.PubSub,
  live_view: [signing_salt: "PHUEWZ7S"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
