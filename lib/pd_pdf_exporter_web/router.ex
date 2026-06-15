defmodule PdPdfExporterWeb.Router do
  use PdPdfExporterWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", PdPdfExporterWeb do
    pipe_through :api

    get "/up", HealthController, :index
  end

  scope "/api", PdPdfExporterWeb do
    pipe_through :api

    post "/pdf", PdfController, :create
  end
end
