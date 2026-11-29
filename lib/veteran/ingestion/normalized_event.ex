defmodule Veteran.Ingestion.NormalizedEvent do
  @moduledoc """
  Harness-independent normalized evidence event contract (REQ-01).
  """

  @enforce_keys [
    :source_event_id,
    :source_kind,
    :source_system,
    :source_object_id,
    :artifact_uri,
    :sha256
  ]

  defstruct [
    :source_event_id,
    :source_kind,
    :source_system,
    :source_scope,
    :source_object_id,
    :source_version,
    :artifact_uri,
    :sha256,
    :occurred_at,
    content_hash_status: "hashed",
    visibility: "project",
    retention_policy: "review_required"
  ]

  @type t :: %__MODULE__{
          source_event_id: String.t(),
          source_kind: String.t(),
          source_system: String.t(),
          source_scope: String.t() | nil,
          source_object_id: String.t(),
          source_version: String.t() | nil,
          artifact_uri: String.t(),
          sha256: String.t(),
          occurred_at: DateTime.t() | nil,
          content_hash_status: String.t(),
          visibility: String.t(),
          retention_policy: String.t()
        }
end
