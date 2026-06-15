defmodule PdPdfExporter.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # PromEx starts first so it captures init events from Phoenix and the BEAM.
      PdPdfExporter.PromEx,
      PdPdfExporterWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:pd_pdf_exporter, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: PdPdfExporter.PubSub},
      # ETS-backed rate limiter guarding the PDF export route.
      PdPdfExporter.RateLimit,
      # Headless-Chrome process pool used to render HTML into PDF documents.
      # Pool size, timeouts, and sandbox flags come from the :chromic_pdf config.
      {ChromicPDF, chromic_pdf_opts()},
      # Start to serve requests, typically the last entry
      PdPdfExporterWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: PdPdfExporter.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    PdPdfExporterWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp chromic_pdf_opts do
    Application.get_env(:pd_pdf_exporter, :chromic_pdf, [])
  end
end
