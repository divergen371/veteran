defmodule Veteran.CommandCodeAdapterTest do
  use ExUnit.Case, async: true

  alias Veteran.Ingestion.Adapters.CommandCode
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

  test "CommandCode adapter incrementally reads only allowed project JSONL, skips checkpoints, classifies noise, and detects vanished entries" do
    tmp_dir = Path.join(System.tmp_dir!(), "veteran_cc_test_#{System.unique_integer([:positive])}")
    allowed_dir = Path.join(tmp_dir, "proj-allowed")
    other_dir = Path.join(tmp_dir, "proj-other")
    File.mkdir_p!(allowed_dir)
    File.mkdir_p!(other_dir)

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    session_file = Path.join(allowed_dir, "ses-1.jsonl")
    checkpoint_file = Path.join(allowed_dir, "ses-1.checkpoints.jsonl")
    other_file = Path.join(other_dir, "ses-2.jsonl")

    File.write!(
      session_file,
      Enum.join(
        [
          Jason.encode!(%{
            "id" => "entry_noise",
            "type" => "tool_result",
            "version" => 1,
            "timestamp" => "2026-11-29T10:00:00Z",
            "cwd" => "/tmp/proj-allowed",
            "message" => %{"command" => "rg foo lib/", "exitCode" => 1, "stderr" => ""}
          }),
          Jason.encode!(%{
            "id" => "entry_fail",
            "type" => "tool_result",
            "version" => 1,
            "timestamp" => "2026-11-29T10:00:01Z",
            "cwd" => "/tmp/proj-allowed",
            "message" => %{"command" => "mix test", "exitCode" => 1, "stderr" => "1 failure"}
          })
        ],
        "\n"
      ) <> "\n"
    )

    # Checkpoint sidecar must be ignored
    File.write!(checkpoint_file, ~s({"id":"chk_1","turnNumber":1}\n))
    # Other project must not be read
    File.write!(other_file, ~s({"id":"entry_other","type":"user","timestamp":"2026-11-29T10:00:02Z"}\n))

    # 1. Initial incremental fetch
    {:ok, res1} =
      CommandCode.fetch_since(%{},
        projects_dir: tmp_dir,
        allowed_project_slug: "proj-allowed",
        known_object_ids: ["entry_gone"]
      )

    assert length(res1.events) == 2

    assert Enum.map(res1.events, &{&1.source_object_id, &1.source_kind}) == [
             {"entry_noise", "exploratory_noise"},
             {"entry_fail", "tool_failure"}
           ]

    assert res1.next_cursor == %{"files" => %{"ses-1.jsonl" => 2}}
    assert res1.vanished_object_ids == ["entry_gone"]

    # 2. Appending a new line only fetches the appended line
    File.write!(
      session_file,
      Jason.encode!(%{
        "id" => "entry_user",
        "type" => "user",
        "version" => 1,
        "timestamp" => "2026-11-29T10:01:00Z",
        "message" => %{"role" => "user"}
      }) <> "\n",
      [:append]
    )

    {:ok, res2} =
      CommandCode.fetch_since(res1.next_cursor,
        projects_dir: tmp_dir,
        allowed_project_slug: "proj-allowed",
        known_object_ids: ["entry_noise", "entry_fail"]
      )

    assert Enum.map(res2.events, &{&1.source_object_id, &1.source_kind}) == [
             {"entry_user", "commandcode_user"}
           ]

    assert res2.next_cursor == %{"files" => %{"ses-1.jsonl" => 3}}
    assert res2.vanished_object_ids == []

    # 3. Path traversal slug is rejected
    assert {:error, {:invalid_project_slug, "../etc"}} =
             CommandCode.fetch_since(%{},
               projects_dir: tmp_dir,
               allowed_project_slug: "../etc"
             )
  end
end
