defmodule PdPdfExporterWeb.FallbackController do
  @moduledoc """
  Translates the error tuples returned by controller actions into JSON
  responses, so failures surface as proper status codes instead of crashes.
  """

  use PdPdfExporterWeb, :controller

  def call(conn, {:error, :missing_source}) do
    conn
    |> put_status(:bad_request)
    |> put_resp_content_type("application/json")
    |> json(%{errors: %{detail: "A non-empty \"html\" or \"url\" field is required."}})
  end

  def call(conn, {:error, :invalid_url}) do
    conn
    |> put_status(:bad_request)
    |> put_resp_content_type("application/json")
    |> json(%{errors: %{detail: "\"url\" must be a valid http or https URL."}})
  end

  def call(conn, {:error, reason}) do
    conn
    |> put_status(:unprocessable_entity)
    |> put_resp_content_type("application/json")
    |> json(%{errors: %{detail: "Failed to render PDF: #{inspect(reason)}"}})
  end
end
