defmodule PdPdfExporter.RateLimit do
  @moduledoc """
  Per-caller rate limiter for the PDF export route.

  Uses Hammer's in-memory ETS backend (no external infrastructure). The actual
  limit/window live in the `:rate_limit` application config; see `check/1`.
  """

  use Hammer, backend: :ets

  @doc """
  Records a hit for `identifier` (e.g. the caller's IP) against the configured
  window and limit.

  Returns `{:allow, count}` when the call is within budget, or
  `{:deny, retry_after_ms}` once the limit is exceeded.
  """
  @spec check(String.t()) :: {:allow, non_neg_integer()} | {:deny, non_neg_integer()}
  def check(identifier) do
    config = Application.get_env(:pd_pdf_exporter, :rate_limit, [])
    scale = Keyword.get(config, :scale_ms, :timer.minutes(1))
    limit = Keyword.get(config, :limit, 10)

    hit("pdf:#{identifier}", scale, limit)
  end
end
