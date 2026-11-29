defmodule Veteran.OpenCodeAdapterTest do
  use ExUnit.Case, async: true

  alias Veteran.Ingestion.Adapters.OpenCode
  alias Veteran.Ingestion.NoiseFilter

  test "NoiseFilter separates exploratory false-error noise from real failures and unknown" do
    assert NoiseFilter.classify(%{command: "rg nonexistent lib/", exit_code: 1, stderr: ""}) ==
             :false_error_noise

    assert NoiseFilter.classify(%{
             command: "ls /no/such/path",
             exit_code: 2,
             stderr: "ls: /no/such/path: No such file or directory"
           }) == :false_error_noise

    assert NoiseFilter.classify(%{
             command: "rg secret /root",
             exit_code: 1,
             stderr: "Permission denied"
           }) == :real_failure

    assert NoiseFilter.classify(%{command: "mix test", exit_code: 1, stderr: "1 failure"}) ==
             :real_failure

    assert NoiseFilter.classify(%{command: "mix test", exit_code: 0, stderr: ""}) == :ok
    assert NoiseFilter.classify(%{command: "mix test", exit_code: nil}) == :unknown

    # Adversarial review regressions: pipelines, chains, side-effecting find, syntax errors
    assert NoiseFilter.classify(%{command: "rg foo lib/ && mix test", exit_code: 1, stderr: ""}) ==
             :real_failure

    assert NoiseFilter.classify(%{command: "find . -name '*.ex' | check", exit_code: 1, stderr: ""}) ==
             :real_failure

    assert NoiseFilter.classify(%{command: "find . -delete", exit_code: 1, stderr: ""}) ==
             :real_failure

    assert NoiseFilter.classify(%{command: "ls -z", exit_code: 1, stderr: "ls: illegal option -- z"}) ==
             :real_failure
  end

  test "OpenCode adapter incrementally reads only allowed project, classifies noise vs failure, and detects vanished parts" do
    tmp_dir = Path.join(System.tmp_dir!(), "veteran_opencode_test_#{System.unique_integer([:positive])}")
    File.mkdir_p!(tmp_dir)
    db_path = Path.join(tmp_dir, "opencode.db")

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    seed_sql = """
    CREATE TABLE project (id TEXT PRIMARY KEY, worktree TEXT);
    CREATE TABLE session (id TEXT PRIMARY KEY, project_id TEXT NOT NULL);
    CREATE TABLE message (id TEXT PRIMARY KEY, session_id TEXT NOT NULL);
    CREATE TABLE part (
      id TEXT PRIMARY KEY,
      message_id TEXT NOT NULL,
      session_id TEXT NOT NULL,
      time_created INTEGER NOT NULL,
      time_updated INTEGER NOT NULL,
      data TEXT NOT NULL
    );

    INSERT INTO project VALUES ('proj_allowed', '/tmp/a'), ('proj_other', '/tmp/b');
    INSERT INTO session VALUES ('ses_1', 'proj_allowed'), ('ses_2', 'proj_other');
    INSERT INTO message VALUES ('msg_1', 'ses_1'), ('msg_2', 'ses_2');

    INSERT INTO part VALUES
      ('prt_noise', 'msg_1', 'ses_1', 1700000001000, 100, '{"type":"tool","command":"rg foo lib/","exit_code":1,"stderr":""}'),
      ('prt_fail',  'msg_1', 'ses_1', 1700000002000, 200, '{"type":"tool","command":"mix test","exit_code":1,"stderr":"Assertion failed"}'),
      ('prt_other', 'msg_2', 'ses_2', 1700000003000, 300, '{"type":"tool","command":"mix test","exit_code":0,"stderr":""}');
    """

    {"", 0} = System.cmd("sqlite3", [db_path, seed_sql])

    # 1. Initial incremental fetch: only proj_allowed parts returned, proj_other excluded
    {:ok, res1} =
      OpenCode.fetch_since(%{},
        db_path: db_path,
        allowed_project_id: "proj_allowed",
        known_object_ids: ["prt_gone"]
      )

    assert length(res1.events) == 2
    assert Enum.map(res1.events, &{&1.source_object_id, &1.source_kind}) == [
             {"prt_noise", "exploratory_noise"},
             {"prt_fail", "tool_failure"}
           ]

    assert res1.next_cursor == %{"last_time_updated" => 200, "last_part_id" => "prt_fail"}
    assert res1.vanished_object_ids == ["prt_gone"]

    # 2. Subsequent fetch with updated cursor returns no new events
    {:ok, res2} =
      OpenCode.fetch_since(res1.next_cursor,
        db_path: db_path,
        allowed_project_id: "proj_allowed",
        known_object_ids: ["prt_noise", "prt_fail"]
      )

    assert res2.events == []
    assert res2.next_cursor == %{"last_time_updated" => 200, "last_part_id" => "prt_fail"}
    assert res2.vanished_object_ids == []
  end
end
