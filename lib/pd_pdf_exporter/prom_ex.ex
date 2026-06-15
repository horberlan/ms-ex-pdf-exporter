defmodule PdPdfExporter.PromEx do
  @moduledoc """
  PromEx setup: exposes Prometheus metrics (BEAM, Phoenix, and PDF rendering)
  and ships the matching Grafana dashboards.

  Metrics are served at `/metrics` via `PromEx.Plug`, mounted in the endpoint.
  """

  use PromEx, otp_app: :pd_pdf_exporter

  alias PromEx.Plugins
  alias PdPdfExporter.PromEx.Plugins.ChromicPdf

  @impl true
  def plugins do
    [
      Plugins.Application,
      Plugins.Beam,
      {Plugins.Phoenix, router: PdPdfExporterWeb.Router, endpoint: PdPdfExporterWeb.Endpoint},
      ChromicPdf
    ]
  end

  @impl true
  def dashboard_assigns do
    [
      datasource_id: "prometheus",
      default_selected_interval: "30s"
    ]
  end

  @impl true
  def dashboards do
    [
      {:prom_ex, "application.json"},
      {:prom_ex, "beam.json"},
      {:prom_ex, "phoenix.json"}
    ]
  end
end
