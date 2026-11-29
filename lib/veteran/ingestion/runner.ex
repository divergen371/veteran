defmodule Veteran.Ingestion.Runner do
  @moduledoc """
  Executes an incremental, idempotent ingestion cycle for any `Veteran.Ingestion.Adapter`.
  Manages `app.ingest_checkpoints`, `app.ingest_receipts`, and `app.evidence` (`vanished` tombstones)
  within a single PostgreSQL transaction.
  """

  alias Veteran.Ingestion.NormalizedEvent
  alias Veteran.Repo

  @type run_summary :: %{
          ingested: non_neg_integer(),
          skipped_duplicates: non_neg_integer(),
          vanished: non_neg_integer(),
          next_cursor: map()
        }

  @spec run(module(), String.t(), keyword()) :: {:ok, run_summary()} | {:error, term()}
  def run(adapter, project_id, opts \\ []) when is_atom(adapter) and is_binary(project_id) do
    connector = adapter.connector_name()
    source_system = adapter.source_system()
    {:ok, proj_bin} = Ecto.UUID.dump(project_id)

    Repo.transaction(fn ->
      cursor = load_cursor(proj_bin, connector)

      case adapter.fetch_since(cursor, opts) do
        {:ok, %{events: events, next_cursor: next_cursor} = fetched} ->
          vanished_ids = Map.get(fetched, :vanished_object_ids, [])

          {ingested, skipped} =
            Enum.reduce(events, {0, 0}, fn %NormalizedEvent{} = ev, {ing, skip} ->
              if record_receipt(proj_bin, connector, ev.source_event_id) do
                upsert_evidence(proj_bin, ev)
                {ing + 1, skip}
              else
                {ing, skip + 1}
              end
            end)

          vanished_count = mark_vanished(proj_bin, source_system, vanished_ids)
          save_cursor(proj_bin, connector, next_cursor)

          %{
            ingested: ingested,
            skipped_duplicates: skipped,
            vanished: vanished_count,
            next_cursor: next_cursor
          }

        {:error, reason} ->
          Repo.rollback(reason)
      end
    end)
  end

  defp load_cursor(proj_bin, connector) do
    case Repo.query!(
           "SELECT cursor_json FROM app.ingest_checkpoints WHERE project_id = $1::uuid AND connector_name = $2",
           [proj_bin, connector]
         ) do
      %{rows: [[cursor]]} when is_map(cursor) -> cursor
      _ -> %{}
    end
  end

  defp record_receipt(proj_bin, connector, source_event_id) do
    %{num_rows: n} =
      Repo.query!(
        """
        INSERT INTO app.ingest_receipts (project_id, connector_name, source_event_id)
        VALUES ($1::uuid, $2, $3)
        ON CONFLICT (project_id, connector_name, source_event_id) DO NOTHING
        """,
        [proj_bin, connector, source_event_id]
      )

    n == 1
  end

  defp upsert_evidence(proj_bin, %NormalizedEvent{} = ev) do
    Repo.query!(
      """
      INSERT INTO app.evidence (
        project_id, source_kind, source_system, source_scope,
        source_object_id, source_version, artifact_uri, sha256,
        content_hash_status, source_state, occurred_at, visibility, retention_policy
      )
      VALUES ($1::uuid, $2, $3, $4, $5, $6, $7, $8, $9, 'active', $10, $11, $12)
      ON CONFLICT (project_id, sha256, artifact_uri)
      DO UPDATE SET source_state = 'active', source_version = EXCLUDED.source_version
      """,
      [
        proj_bin,
        ev.source_kind,
        ev.source_system,
        ev.source_scope,
        ev.source_object_id,
        ev.source_version,
        ev.artifact_uri,
        ev.sha256,
        ev.content_hash_status,
        ev.occurred_at,
        ev.visibility,
        ev.retention_policy
      ]
    )
  end

  defp mark_vanished(_proj_bin, _source_system, []), do: 0

  defp mark_vanished(proj_bin, source_system, vanished_ids) do
    %{num_rows: n} =
      Repo.query!(
        """
        UPDATE app.evidence
        SET source_state = 'vanished'
        WHERE project_id = $1::uuid
          AND source_system = $2
          AND source_object_id = ANY($3::text[])
          AND source_state <> 'vanished'
        """,
        [proj_bin, source_system, vanished_ids]
      )

    n
  end

  defp save_cursor(proj_bin, connector, next_cursor) do
    Repo.query!(
      """
      INSERT INTO app.ingest_checkpoints (project_id, connector_name, cursor_json, updated_at)
      VALUES ($1::uuid, $2, $3::jsonb, now())
      ON CONFLICT (project_id, connector_name)
      DO UPDATE SET cursor_json = EXCLUDED.cursor_json, updated_at = now()
      """,
      [proj_bin, connector, next_cursor]
    )
  end
end
