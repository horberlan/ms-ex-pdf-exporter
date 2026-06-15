import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :pd_pdf_exporter, PdPdfExporterWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "z689UCZCrKnxE4El2C9dRC8WOrJ4Y3BNeGTR8nxM7xenfKbDNA5jHpBYYYKSNXNv",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime
