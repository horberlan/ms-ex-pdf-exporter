defmodule PdPdfExporterWeb.HealthController do
  @moduledoc """
  Liveness probe for orchestrators (Kubernetes, ECS, Render, ...).

  Intentionally cheap — it does not exercise Chrome, so it stays fast enough to
  poll frequently. It only confirms the BEAM and the HTTP endpoint are serving.
  """

  use PdPdfExporterWeb, :controller

  def index(conn, _params) do
    json(conn, %{status: "ok"})
  end
end
