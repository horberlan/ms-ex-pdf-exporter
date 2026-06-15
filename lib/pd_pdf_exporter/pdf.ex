defmodule PdPdfExporter.Pdf do
  @moduledoc """
  PDF generation context.

  Renders HTML documents into PDF binaries using ChromicPDF (headless Chrome).
  Controllers should depend on this module rather than calling ChromicPDF
  directly, so that rendering concerns (page size, headers/footers, PDF/A) can
  grow here without leaking into the web layer.
  """

  @type render_option :: {:size, atom()} | {:header, iodata()} | {:footer, iodata()}

  @doc """
  Renders an HTML string into a PDF binary.

  The HTML is passed to Chrome as an in-memory source, so no temporary files
  are written and Chrome never needs network access to this application.

  Supported options are forwarded to `ChromicPDF.Template` — e.g. `:size`,
  `:header`, `:footer`.
  """
  @spec render_html(String.t(), [render_option()]) ::
          {:ok, binary()} | {:error, term()}
  def render_html(html, options \\ []) when is_binary(html) do
    [content: html]
    |> Keyword.merge(options)
    |> ChromicPDF.Template.source_and_options()
    |> ChromicPDF.print_to_pdf(telemetry_metadata: %{source: "html"})
    |> decode_pdf()
  end

  @doc """
  Renders a remote web page into a PDF binary.

  Chrome navigates to `url`, waits for the page to finish loading (running its
  JavaScript and fetching its assets), and prints the result.

  Only `http`/`https` URLs are accepted. Schemes such as `file`, `ftp`, or
  `data` are rejected to limit the SSRF/local-file surface of pointing a
  browser at caller-controlled locations.
  """
  @spec render_url(String.t()) :: {:ok, binary()} | {:error, term()}
  def render_url(url) when is_binary(url) do
    with {:ok, safe_url} <- validate_url(url) do
      {:url, safe_url}
      |> ChromicPDF.print_to_pdf(telemetry_metadata: %{source: "url"})
      |> decode_pdf()
    end
  end

  defp validate_url(url) do
    case URI.parse(url) do
      %URI{scheme: scheme, host: host}
      when scheme in ["http", "https"] and is_binary(host) and host != "" ->
        {:ok, url}

      _invalid ->
        {:error, :invalid_url}
    end
  end

  # ChromicPDF returns the rendered PDF Base64-encoded; decode it into the raw
  # binary so it can be streamed straight to the HTTP response.
  defp decode_pdf({:ok, base64_pdf}), do: {:ok, Base.decode64!(base64_pdf)}
  defp decode_pdf({:error, _reason} = error), do: error
end
