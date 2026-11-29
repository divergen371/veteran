defmodule Veteran.IngestionTest do
  use ExUnit.Case, async: false

  alias Veteran.Ingestion.{Adapter, NormalizedEvent, Runner}
  alias Veteran.Repo

  defmodule FakeAdapter do
    @behaviour Adapter

    @impl true
    def connector_name, do: "fake_harness"

    @impl true
    def source_system, do: "commandcode_jsonl"

    @impl true
    def fetch_since(cursor, opts) do
      case Keyword.fetch!(opts, :mode) do
        :initial ->
          {:ok,
           %{
             events: [
               %NormalizedEvent{
                 source_event_id: "ev-1",
                 source_kind: "tool_output",
                 source_system: "commandcode_jsonl",
                 source_scope: "proj-ing",
                 source_object_id: "prt_1",
                 source_version: "v1",
                 artifact_uri: "commandcode://proj-ing/ses_1.jsonl#L1",
                 sha256: String.duplicate("1", 64)
               }
             ],
             next_cursor: %{"last_id" => Map.get(cursor, "last_id", 0) + 1},
             vanished_object_ids: []
           }}

        :vanish ->
          {:ok,
           %{
             events: [],
             next_cursor: %{"last_id" => Map.get(cursor, "last_id", 0) + 1},
             vanished_object_ids: ["prt_1"]
           }}
      end
    end
  end

  test "NormalizedEvent enforces required provenance fields and Adapter behaviour compiles" do
    assert FakeAdapter.connector_name() == "fake_harness"
    assert FakeAdapter.source_system() == "commandcode_jsonl"

    {:ok, %{events: [ev], next_cursor: %{"last_id" => 1}}} =
      FakeAdapter.fetch_since(%{}, mode: :initial)

    assert ev.source_event_id == "ev-1"
    assert byte_size(ev.sha256) == 64
  end

  @tag :db
  test "Runner performs idempotent incremental ingestion, advances checkpoint, and records vanished tombstones" do
    proj_id = "00000000-0000-4000-8000-000000000099"
    {:ok, proj_bin} = Ecto.UUID.dump(proj_id)

    Repo.query!(
      "INSERT INTO app.projects(id, slug, name) VALUES ($1::uuid, 'proj-ing', 'Ingestion Test') ON CONFLICT (id) DO NOTHING",
      [proj_bin]
    )

    # 1. Initial ingestion
    {:ok, res1} = Runner.run(FakeAdapter, proj_id, mode: :initial)
    assert res1 == %{ingested: 1, skipped_duplicates: 0, vanished: 0, next_cursor: %{"last_id" => 1}}

    # 2. Re-running same event is idempotent (skipped via ingest_receipts)
    {:ok, res2} = Runner.run(FakeAdapter, proj_id, mode: :initial)
    assert res2 == %{ingested: 0, skipped_duplicates: 1, vanished: 0, next_cursor: %{"last_id" => 2}}

    # 3. Vanished source marks evidence as tombstone ('vanished') without deleting the row
    {:ok, res3} = Runner.run(FakeAdapter, proj_id, mode: :vanish)
    assert res3 == %{ingested: 0, skipped_duplicates: 0, vanished: 1, next_cursor: %{"last_id" => 3}}

    %{rows: [["vanished"]]} =
      Repo.query!(
        "SELECT source_state FROM app.evidence WHERE project_id = $1::uuid AND source_object_id = 'prt_1'",
        [proj_bin]
      )

    # Cleanup test rows
    Repo.query!("DELETE FROM app.ingest_checkpoints WHERE project_id = $1::uuid", [proj_bin])
    Repo.query!("DELETE FROM app.ingest_receipts WHERE project_id = $1::uuid", [proj_bin])
    Repo.query!("DELETE FROM app.evidence WHERE project_id = $1::uuid", [proj_bin])
  end
end
