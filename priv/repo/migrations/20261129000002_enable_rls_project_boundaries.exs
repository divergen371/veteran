defmodule Veteran.Repo.Migrations.EnableRlsProjectBoundaries do
  use Ecto.Migration

  @doc """
  Enables FORCE ROW LEVEL SECURITY on core knowledge tables using
  `current_setting('app.current_project_id', true)`.
  - SELECT: own project rows OR `sharing_scope = 'global_approved'`
  - INSERT / UPDATE / DELETE: own project rows only (fail-closed when unset)
  """
  def up do
    execute("ALTER TABLE app.knowledge_items ENABLE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_items FORCE ROW LEVEL SECURITY")

    execute("""
    CREATE POLICY knowledge_items_select_policy ON app.knowledge_items
      FOR SELECT
      USING (
        owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
        OR sharing_scope = 'global_approved'
      )
    """)

    execute("""
    CREATE POLICY knowledge_items_write_policy ON app.knowledge_items
      FOR ALL
      USING (
        owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
      )
      WITH CHECK (
        owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
      )
    """)

    execute("ALTER TABLE app.knowledge_revisions ENABLE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_revisions FORCE ROW LEVEL SECURITY")

    execute("""
    CREATE POLICY knowledge_revisions_select_policy ON app.knowledge_revisions
      FOR SELECT
      USING (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND (
              ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
              OR ki.sharing_scope = 'global_approved'
            )
        )
      )
    """)

    execute("""
    CREATE POLICY knowledge_revisions_write_policy ON app.knowledge_revisions
      FOR ALL
      USING (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
        )
      )
      WITH CHECK (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
        )
      )
    """)

    execute("ALTER TABLE app.knowledge_effective_states ENABLE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_effective_states FORCE ROW LEVEL SECURITY")

    execute("""
    CREATE POLICY knowledge_effective_states_select_policy ON app.knowledge_effective_states
      FOR SELECT
      USING (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND (
              ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
              OR ki.sharing_scope = 'global_approved'
            )
        )
      )
    """)

    execute("""
    CREATE POLICY knowledge_effective_states_write_policy ON app.knowledge_effective_states
      FOR ALL
      USING (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
        )
      )
      WITH CHECK (
        EXISTS (
          SELECT 1 FROM app.knowledge_items ki
          WHERE ki.id = item_id
            AND ki.owner_project_id = NULLIF(current_setting('app.current_project_id', true), '')::uuid
        )
      )
    """)
  end

  def down do
    execute("DROP POLICY IF EXISTS knowledge_effective_states_write_policy ON app.knowledge_effective_states")
    execute("DROP POLICY IF EXISTS knowledge_effective_states_select_policy ON app.knowledge_effective_states")
    execute("ALTER TABLE app.knowledge_effective_states NO FORCE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_effective_states DISABLE ROW LEVEL SECURITY")

    execute("DROP POLICY IF EXISTS knowledge_revisions_write_policy ON app.knowledge_revisions")
    execute("DROP POLICY IF EXISTS knowledge_revisions_select_policy ON app.knowledge_revisions")
    execute("ALTER TABLE app.knowledge_revisions NO FORCE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_revisions DISABLE ROW LEVEL SECURITY")

    execute("DROP POLICY IF EXISTS knowledge_items_write_policy ON app.knowledge_items")
    execute("DROP POLICY IF EXISTS knowledge_items_select_policy ON app.knowledge_items")
    execute("ALTER TABLE app.knowledge_items NO FORCE ROW LEVEL SECURITY")
    execute("ALTER TABLE app.knowledge_items DISABLE ROW LEVEL SECURITY")
  end
end
