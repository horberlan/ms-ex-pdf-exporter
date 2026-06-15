defmodule PdPdfExporter.PromEx.Plugins.ChromicPdf do
  @moduledoc """
  PromEx plugin exposing PDF rendering metrics from ChromicPDF's telemetry.

  ChromicPDF emits `[:chromic_pdf, :print_to_pdf, :start | :stop | :exception]`.
  The `:source` tag ("html"/"url") is supplied per render via the
  `:telemetry_metadata` option in `PdPdfExporter.Pdf`.
  """

  use PromEx.Plugin

  @impl true
  def event_metrics(_opts) do
    Event.build(
      :pd_pdf_exporter_chromic_pdf_event_metrics,
      [
        distribution(
          [:pd_pdf_exporter, :chromic_pdf, :print_to_pdf, :duration, :milliseconds],
          event_name: [:chromic_pdf, :print_to_pdf, :stop],
          measurement: :duration,
          description: "Time taken to render a PDF.",
          reporter_options: [buckets: exponential!(50, 2, 10)],
          tags: [:source],
          tag_values: &source_tag/1,
          unit: {:native, :millisecond}
        ),
        counter(
          [:pd_pdf_exporter, :chromic_pdf, :print_to_pdf, :stop, :total],
          event_name: [:chromic_pdf, :print_to_pdf, :stop],
          description: "Total number of successful PDF renders.",
          tags: [:source],
          tag_values: &source_tag/1
        ),
        counter(
          [:pd_pdf_exporter, :chromic_pdf, :print_to_pdf, :exception, :total],
          event_name: [:chromic_pdf, :print_to_pdf, :exception],
          description: "Total number of failed PDF renders.",
          tags: [:source],
          tag_values: &source_tag/1
        )
      ]
    )
  end

  defp source_tag(metadata) do
    %{source: Map.get(metadata, :source, "unknown")}
  end
end
