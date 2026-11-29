defmodule Veteran.BitemporalRlsIntegrationTest do
  use ExUnit.Case, async: false

  @moduletag :db

  alias Veteran.Repo

  @proj_a "00000000-0000-4000-8000-000000000001"
  @proj_b "00000000-0000-4000-8000-000000000002"
  @item_a "00000000-0000-4000-8000-000000000010"
  @item_b_priv "00000000-0000-4000-8000-000000000020"
  @item_b_glob "00000000-0000-4000-8000-000000000021"
  @rev_1 "00000000-0000-4000-8000-000000000011"
  @rev_2 "00000000-0000-4000-8000-000000000012"

  setup do
    # Seed projects (projects table is not RLS-gated for insert in P1-01 fixture)
    Repo.query!(
      """
      INSERT INTO app.projects(id, slug, name)
      VALUES ($1::uuid, 'proj-a', 'Project A'), ($2::uuid, 'proj-b', 'Project B')
      ON CONFLICT (id) DO NOTHING
      """,
      [uuid_bin(@proj_a), uuid_bin(@proj_b)]
    )

    :ok
  end

  test "bitemporal as-of replay returns old revision for 2026-02 and corrected revision for 2026-04, and rejects overlapping projection" do
    Repo.transaction(fn ->
      set_local_project!(@proj_a)

      Repo.query!(
        "INSERT INTO app.knowledge_items(id, owner_project_id, kind, sharing_scope) VALUES ($1::uuid, $2::uuid, 'principle', 'project_only')",
        [uuid_bin(@item_a), uuid_bin(@proj_a)]
      )

      Repo.query!(
        """
        INSERT INTO app.knowledge_revisions(id, item_id, revision_number, statement, derivation, support_status, content_sha256)
        VALUES
          ($1::uuid, $3::uuid, 1, '暫定的な原因推定', 'inferred', 'unverified', repeat('a', 64)),
          ($2::uuid, $3::uuid, 2, '後日に得られた原因解釈', 'inferred', 'corroborated', repeat('b', 64))
        """,
        [uuid_bin(@rev_1), uuid_bin(@rev_2), uuid_bin(@item_a)]
      )

      Repo.query!(
        """
        INSERT INTO app.knowledge_effective_states(item_id, revision_id, valid_range, system_range, lifecycle)
        VALUES
          ($1::uuid, $2::uuid, tstzrange('2026-01-01 00:00+00', NULL, '[)'), tstzrange('2026-01-10 00:00+00', '2026-03-01 00:00+00', '[)'), 'validated'),
          ($1::uuid, $3::uuid, tstzrange('2026-01-01 00:00+00', NULL, '[)'), tstzrange('2026-03-01 00:00+00', NULL, '[)'), 'promoted')
        """,
        [uuid_bin(@item_a), uuid_bin(@rev_1), uuid_bin(@rev_2)]
      )

      # known_at = 2026-02 -> rev_1
      %{rows: [[before_rev]]} =
        Repo.query!(
          """
          SELECT revision_id::text FROM app.knowledge_effective_states
          WHERE item_id = $1::uuid
            AND valid_range @> '2026-02-01 00:00+00'::timestamptz
            AND system_range @> '2026-02-01 00:00+00'::timestamptz
          """,
          [uuid_bin(@item_a)]
        )

      assert before_rev == @rev_1

      # known_at = 2026-04 -> rev_2
      %{rows: [[after_rev]]} =
        Repo.query!(
          """
          SELECT revision_id::text FROM app.knowledge_effective_states
          WHERE item_id = $1::uuid
            AND valid_range @> '2026-02-01 00:00+00'::timestamptz
            AND system_range @> '2026-04-01 00:00+00'::timestamptz
          """,
          [uuid_bin(@item_a)]
        )

      assert after_rev == @rev_2

      # Overlapping bitemporal projection must be rejected with exclusion_violation (23P01)
      Repo.query!("SAVEPOINT overlap_check")

      {:error, %Postgrex.Error{postgres: %{code: :exclusion_violation}}} =
        Repo.query(
          """
          INSERT INTO app.knowledge_effective_states(item_id, revision_id, valid_range, system_range, lifecycle)
          VALUES (
            $1::uuid,
            $2::uuid,
            tstzrange('2026-02-01 00:00+00', NULL, '[)'),
            tstzrange('2026-03-15 00:00+00', NULL, '[)'),
            'promoted'
          )
          """,
          [uuid_bin(@item_a), uuid_bin(@rev_2)]
        )

      Repo.query!("ROLLBACK TO SAVEPOINT overlap_check")
      Repo.rollback(:test_done)
    end)
  end

  test "RLS blocks cross-project project_only reads/writes, allows global_approved reads only, fails closed when unset, and rejects DISABLE RLS" do
    # Seed Project B rows inside Project B's transaction
    Repo.transaction(fn ->
      set_local_project!(@proj_b)

      Repo.query!(
        """
        INSERT INTO app.knowledge_items(id, owner_project_id, kind, sharing_scope)
        VALUES
          ($1::uuid, $3::uuid, 'principle', 'project_only'),
          ($2::uuid, $3::uuid, 'principle', 'global_approved')
        ON CONFLICT (id) DO NOTHING
        """,
        [uuid_bin(@item_b_priv), uuid_bin(@item_b_glob), uuid_bin(@proj_b)]
      )
    end)

    # As Project A: cannot see project_only, can see global_approved, cannot update either
    Repo.transaction(fn ->
      set_local_project!(@proj_a)

      %{rows: visible_ids} =
        Repo.query!("SELECT id::text FROM app.knowledge_items ORDER BY id")

      ids = List.flatten(visible_ids)
      refute @item_b_priv in ids
      assert @item_b_glob in ids

      %{num_rows: updated_priv} =
        Repo.query!(
          "UPDATE app.knowledge_items SET kind = 'finding' WHERE id = $1::uuid",
          [uuid_bin(@item_b_priv)]
        )

      %{num_rows: updated_glob} =
        Repo.query!(
          "UPDATE app.knowledge_items SET kind = 'finding' WHERE id = $1::uuid",
          [uuid_bin(@item_b_glob)]
        )

      assert updated_priv == 0
      assert updated_glob == 0
    end)

    # Fail-closed when app.current_project_id is unset
    Repo.transaction(fn ->
      %{rows: visible_ids} =
        Repo.query!("SELECT id::text FROM app.knowledge_items")

      ids = List.flatten(visible_ids)
      refute @item_b_priv in ids
      assert @item_b_glob in ids
    end)

    # app role cannot disable RLS (table is owned by migrator)
    {:error, %Postgrex.Error{postgres: %{code: :insufficient_privilege}}} =
      Repo.query("ALTER TABLE app.knowledge_items DISABLE ROW LEVEL SECURITY")

    # Cleanup Project B rows
    Repo.transaction(fn ->
      set_local_project!(@proj_b)

      Repo.query!(
        "DELETE FROM app.knowledge_items WHERE id IN ($1::uuid, $2::uuid)",
        [uuid_bin(@item_b_priv), uuid_bin(@item_b_glob)]
      )
    end)
  end

  defp set_local_project!(project_id) do
    Repo.query!("SELECT set_config('app.current_project_id', $1, true)", [project_id])
  end

  defp uuid_bin(uuid_str) do
    {:ok, bin} = Ecto.UUID.dump(uuid_str)
    bin
  end
end
