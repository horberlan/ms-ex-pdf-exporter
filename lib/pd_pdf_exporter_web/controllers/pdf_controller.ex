defmodule PdPdfExporterWeb.PdfController do
  @moduledoc """
  Receives an HTML document over HTTP and responds with the rendered PDF.
  """

  use PdPdfExporterWeb, :controller

  alias PdPdfExporter.Pdf
  alias PdPdfExporter.RateLimit

  action_fallback PdPdfExporterWeb.FallbackController

  plug :rate_limit when action in [:create]

  # Sheds load with a 429 once a caller exceeds the configured budget, before
  # the request reaches the (expensive) Chrome pool.
  #
  # `conn.remote_ip` is the direct peer. Behind a reverse proxy/load balancer,
  # add a `RemoteIp` plug upstream so this keys on the real client IP.
  defp rate_limit(conn, _opts) do
    identifier = :inet.ntoa(conn.remote_ip)

    case RateLimit.check(to_string(identifier)) do
      {:allow, _count} ->
        conn

      {:deny, retry_after_ms} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(div(retry_after_ms, 1000)))
        |> put_resp_content_type("application/json")
        |> send_resp(
          429,
          Jason.encode!(%{errors: %{detail: "Rate limit exceeded. Retry later."}})
        )
        |> halt()
    end
  end

  @doc """
  `POST /api/pdf`

  Accepts a JSON body with exactly one source — either inline HTML or the URL
  of a page to render — plus an optional `"filename"` for the
  `Content-Disposition` header:

      {"html": "<h1>Hello</h1>", "filename": "report.pdf"}
      {"url": "https://example.com", "filename": "page.pdf"}

  Responds with `application/pdf` on success.
  """
  def create(conn, %{"html" => html}) when is_binary(html) and html != "" do
    send_pdf(conn, Pdf.render_html(html))
  end

  def create(conn, %{"url" => url}) when is_binary(url) and url != "" do
    send_pdf(conn, Pdf.render_url(url))
  end

  def create(_conn, _params) do
    {:error, :missing_source}
  end

  defp send_pdf(conn, {:ok, pdf}) do
    filename = Map.get(conn.params, "filename", "document.pdf")

    conn
    |> put_resp_content_type("application/pdf")
    |> put_resp_header("content-disposition", ~s(attachment; filename="#{filename}"))
    |> send_resp(200, pdf)
  end

  defp send_pdf(_conn, {:error, _reason} = error), do: error
end
