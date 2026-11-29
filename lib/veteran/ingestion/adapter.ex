defmodule Veteran.Ingestion.Adapter do
  @moduledoc """
  Behaviour implemented by each harness ingestion adapter (OpenCode, Codex, Hermes, etc.).
  """

  alias Veteran.Ingestion.NormalizedEvent

  @type fetch_result :: %{
          required(:events) => [NormalizedEvent.t()],
          required(:next_cursor) => map(),
          optional(:vanished_object_ids) => [String.t()]
        }

  @callback connector_name() :: String.t()
  @callback source_system() :: String.t()
  @callback fetch_since(cursor :: map(), opts :: keyword()) ::
              {:ok, fetch_result()} | {:error, term()}
end
