defmodule Veteran.Ingestion.Adapters.OpenCode do
  @moduledoc """
  Read-only incremental ingestion adapter for OpenCode's local SQLite database (`opencode.db`).
  Uses the system `sqlite3` CLI with `-readonly -json` and `.timeout` so the BEAM VM never loads
  native SQLite NIFs and the source DB is never opened for writing (ADR 0003 / REQ-01).
  """

  @behaviour Veteran.Ingestion.Adapter

  alias Veteran.Ingestion.{NoiseFilter, NormalizedEvent}

  @default_busy_timeout_ms 5000

  @impl true
  def connector_name, do: "opencode"

  @impl true
  def source_system, do: "opencode_sqlite"

  @impl true
  def fetch_since(cursor, opts) do
    db_path = Keyword.fetch!(opts, :db_path)
    allowed_project = Keyword.fetch!(opts, :allowed_project_id)
    known_object_ids = Keyword.get(opts, :known_object_ids, [])
    busy_timeout_ms = parse_positive_int(Keyword.get(opts, :busy_timeout_ms), @default_busy_timeout_ms)
    last_updated = parse_cursor_int(Map.get(cursor, "last_time_updated", 0))
    last_part_id = Map.get(cursor, "last_part_id", "")

    with {:ok, abs_db_path} <- ensure_readable_file(db_path),
         :ok <- validate_identifier(allowed_project),
         :ok <- validate_optional_identifier(last_part_id),
         {:ok, rows} <- query_parts(abs_db_path, allowed_project, last_updated, last_part_id, busy_timeout_ms),
         {:ok, existing_ids} <- query_existing_part_ids(abs_db_path, allowed_project, busy_timeout_ms) do
      events = Enum.map(rows, &to_normalized_event(&1, abs_db_path))

      {next_updated, next_part_id} =
        case List.last(rows) do
          nil -> {last_updated, last_part_id}
          last -> {parse_cursor_int(last["time_updated"]), last["part_id"] || last_part_id}
        end

      existing_set = MapSet.new(existing_ids)

      vanished =
        known_object_ids
        |> Enum.reject(&MapSet.member?(existing_set, &1))

      {:ok,
       %{
         events: events,
         next_cursor: %{"last_time_updated" => next_updated, "last_part_id" => next_part_id},
         vanished_object_ids: vanished
       }}
    end
  end

  defp ensure_readable_file(path) when is_binary(path) do
    expanded = Path.expand(path)
    if File.regular?(expanded), do: {:ok, expanded}, else: {:error, {:db_not_found, path}}
  end

  defp ensure_readable_file(other), do: {:error, {:invalid_db_path, other}}

  defp validate_identifier(id) when is_binary(id) do
    if Regex.match?(~r/\A[A-Za-z0-9._:\/-]{1,256}\z/, id) do
      :ok
    else
      {:error, {:invalid_project_identifier, id}}
    end
  end

  defp validate_identifier(other), do: {:error, {:invalid_project_identifier, other}}

  defp validate_optional_identifier(""), do: :ok
  defp validate_optional_identifier(id), do: validate_identifier(id)

  defp parse_cursor_int(v) when is_integer(v) and v >= 0, do: v
  defp parse_cursor_int(_), do: 0

  defp parse_positive_int(v, _default) when is_integer(v) and v > 0, do: v
  defp parse_positive_int(_, default), do: default

  defp query_parts(db_path, allowed_project, last_updated, last_part_id, busy_timeout_ms) do
    sql = """
    SELECT
      p.id AS part_id,
      p.message_id AS message_id,
      p.session_id AS session_id,
      s.project_id AS project_id,
      p.time_created AS time_created,
      p.time_updated AS time_updated,
      p.data AS data
    FROM part p
    JOIN session s ON s.id = p.session_id
    WHERE s.project_id = '#{allowed_project}'
      AND (
        p.time_updated > #{last_updated}
        OR (p.time_updated = #{last_updated} AND p.id > '#{last_part_id}')
      )
    ORDER BY p.time_updated ASC, p.id ASC;
    """

    run_sqlite_json(db_path, sql, busy_timeout_ms)
  end

  defp query_existing_part_ids(db_path, allowed_project, busy_timeout_ms) do
    sql = """
    SELECT p.id AS part_id
    FROM part p
    JOIN session s ON s.id = p.session_id
    WHERE s.project_id = '#{allowed_project}';
    """

    case run_sqlite_json(db_path, sql, busy_timeout_ms) do
      {:ok, rows} -> {:ok, Enum.map(rows, & &1["part_id"])}
      error -> error
    end
  end

  defp run_sqlite_json(db_path, sql, busy_timeout_ms) do
    args = ["-readonly", "-json", "-cmd", ".timeout #{busy_timeout_ms}", db_path, sql]

    case System.cmd("sqlite3", args, stderr_to_stdout: true) do
      {"", 0} ->
        {:ok, []}

      {output, 0} ->
        case Jason.decode(output) do
          {:ok, list} when is_list(list) -> {:ok, list}
          {:error, reason} -> {:error, {:json_decode_failed, reason}}
        end

      {err, code} ->
        {:error, {:sqlite3_failed, code, String.trim(err)}}
    end
  end

  defp to_normalized_event(row, db_path) do
    raw_data = row["data"] || ""
    sha = :crypto.hash(:sha256, raw_data) |> Base.encode16(case: :lower)
    source_kind = classify_part_kind(raw_data)
    updated_str = to_string(row["time_updated"] || 0)

    occurred_at =
      case row["time_created"] do
        ms when is_integer(ms) and ms > 0 -> DateTime.from_unix!(ms, :millisecond)
        _ -> nil
      end

    %NormalizedEvent{
      source_event_id: "#{row["part_id"]}:#{updated_str}",
      source_kind: source_kind,
      source_system: source_system(),
      source_scope: row["project_id"],
      source_object_id: row["part_id"],
      source_version: updated_str,
      artifact_uri: "opencode://#{Path.basename(db_path)}/#{row["session_id"]}/#{row["part_id"]}",
      sha256: sha,
      occurred_at: occurred_at
    }
  end

  defp classify_part_kind(raw_data) do
    case Jason.decode(raw_data) do
      {:ok, %{"type" => "tool", "command" => cmd, "exit_code" => code} = map} ->
        case NoiseFilter.classify(%{
               command: cmd,
               exit_code: code,
               stderr: Map.get(map, "stderr", "")
             }) do
          :false_error_noise -> "exploratory_noise"
          :real_failure -> "tool_failure"
          :ok -> "tool_output"
          :unknown -> "tool_unknown"
        end

      {:ok, %{"type" => type}} when is_binary(type) ->
        "opencode_#{type}"

      _ ->
        "opencode_part"
    end
  end
end
