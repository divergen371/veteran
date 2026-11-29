defmodule Veteran.Ingestion.Adapters.CommandCode do
  @moduledoc """
  Read-only incremental ingestion adapter for Command Code's local JSONL transcripts
  (`~/.commandcode/projects/<project_slug>/<session_id>.jsonl`).

  - Ignores `*.checkpoints.jsonl` sidecar files.
  - Enforces strict project slug validation to prevent path traversal.
  - Tracks per-file line offsets in `next_cursor["files"]` so appended lines are ingested
    incrementally without timestamp tie loss.
  - Classifies tool execution results via `Veteran.Ingestion.NoiseFilter`.
  """

  @behaviour Veteran.Ingestion.Adapter

  alias Veteran.Ingestion.{NoiseFilter, NormalizedEvent}

  @impl true
  def connector_name, do: "commandcode"

  @impl true
  def source_system, do: "commandcode_jsonl"

  @impl true
  def fetch_since(cursor, opts) do
    projects_dir = Keyword.fetch!(opts, :projects_dir)
    allowed_slug = Keyword.fetch!(opts, :allowed_project_slug)
    known_object_ids = Keyword.get(opts, :known_object_ids, [])
    prev_files = normalize_file_cursors(Map.get(cursor, "files", %{}))

    with :ok <- validate_slug(allowed_slug),
         {:ok, project_path} <- resolve_project_dir(projects_dir, allowed_slug) do
      jsonl_files = list_session_jsonl_files(project_path)

      {events, next_files, seen_ids} =
        Enum.reduce(jsonl_files, {[], prev_files, MapSet.new()}, fn file_path,
                                                                    {ev_acc, cur_acc, id_acc} ->
          filename = Path.basename(file_path)
          session_id = Path.rootname(filename)
          last_line = Map.get(cur_acc, filename, 0)

          {file_events, max_line, file_ids} =
            read_session_file(file_path, allowed_slug, session_id, last_line)

          {
            ev_acc ++ file_events,
            Map.put(cur_acc, filename, max_line),
            MapSet.union(id_acc, file_ids)
          }
        end)

      vanished =
        known_object_ids
        |> Enum.reject(&MapSet.member?(seen_ids, &1))

      {:ok,
       %{
         events: events,
         next_cursor: %{"files" => next_files},
         vanished_object_ids: vanished
       }}
    end
  end

  defp validate_slug(slug) when is_binary(slug) do
    if Regex.match?(~r/\A[A-Za-z0-9._-]{1,256}\z/, slug) and slug not in [".", ".."] do
      :ok
    else
      {:error, {:invalid_project_slug, slug}}
    end
  end

  defp validate_slug(other), do: {:error, {:invalid_project_slug, other}}

  defp resolve_project_dir(projects_dir, slug) when is_binary(projects_dir) do
    base = Path.expand(projects_dir)
    target = Path.expand(slug, base)

    cond do
      not String.starts_with?(target, base <> "/") ->
        {:error, {:path_traversal_rejected, slug}}

      not File.dir?(target) ->
        {:error, {:project_dir_not_found, target}}

      true ->
        {:ok, target}
    end
  end

  defp resolve_project_dir(other, _slug), do: {:error, {:invalid_projects_dir, other}}

  defp list_session_jsonl_files(project_path) do
    project_path
    |> Path.join("*.jsonl")
    |> Path.wildcard()
    |> Enum.reject(&String.ends_with?(&1, ".checkpoints.jsonl"))
    |> Enum.sort()
  end

  defp normalize_file_cursors(map) when is_map(map) do
    Map.new(map, fn
      {k, v} when is_binary(k) and is_integer(v) and v >= 0 -> {k, v}
      {k, _} -> {to_string(k), 0}
    end)
  end

  defp normalize_file_cursors(_), do: %{}

  defp read_session_file(file_path, slug, session_id, last_line) do
    file_path
    |> File.stream!()
    |> Stream.with_index(1)
    |> Enum.reduce({[], last_line, MapSet.new()}, fn {raw_line, line_num}, {evs, max_l, ids} ->
      trimmed = String.trim(raw_line)

      if trimmed == "" do
        {evs, max(max_l, line_num), ids}
      else
        case Jason.decode(trimmed) do
          {:ok, obj} when is_map(obj) ->
            obj_id = extract_object_id(obj, session_id, line_num)
            ids = MapSet.put(ids, obj_id)

            if line_num > last_line do
              ev = to_normalized_event(obj, trimmed, slug, session_id, obj_id, line_num)
              {evs ++ [ev], max(max_l, line_num), ids}
            else
              {evs, max(max_l, line_num), ids}
            end

          _ ->
            {evs, max(max_l, line_num), ids}
        end
      end
    end)
  end

  defp extract_object_id(obj, session_id, line_num) do
    case obj["id"] do
      id when is_binary(id) and id != "" -> id
      _ -> "#{session_id}:line:#{line_num}"
    end
  end

  defp to_normalized_event(obj, raw_line, slug, session_id, obj_id, line_num) do
    sha = :crypto.hash(:sha256, raw_line) |> Base.encode16(case: :lower)
    source_kind = classify_entry_kind(obj)

    occurred_at =
      case obj["timestamp"] do
        ts when is_binary(ts) ->
          case DateTime.from_iso8601(ts) do
            {:ok, dt, _offset} -> dt
            _ -> nil
          end

        _ ->
          nil
      end

    %NormalizedEvent{
      source_event_id: "#{session_id}:#{obj_id}:#{line_num}",
      source_kind: source_kind,
      source_system: source_system(),
      source_scope: slug,
      source_object_id: obj_id,
      source_version: to_string(obj["version"] || line_num),
      artifact_uri: "commandcode://#{slug}/#{session_id}.jsonl#L#{line_num}",
      sha256: sha,
      occurred_at: occurred_at
    }
  end

  defp classify_entry_kind(obj) do
    msg = obj["message"]

    case extract_tool_exec(msg) do
      {:ok, tool_map} ->
        case NoiseFilter.classify(tool_map) do
          :false_error_noise -> "exploratory_noise"
          :real_failure -> "tool_failure"
          :ok -> "tool_output"
          :unknown -> "tool_unknown"
        end

      :none ->
        case obj["type"] do
          t when is_binary(t) and t != "" -> "commandcode_#{t}"
          _ -> "commandcode_entry"
        end
    end
  end

  defp extract_tool_exec(%{"command" => cmd} = msg) when is_binary(cmd) do
    exit_code = Map.get(msg, "exit_code", Map.get(msg, "exitCode"))
    stderr = Map.get(msg, "stderr", "")
    {:ok, %{command: cmd, exit_code: exit_code, stderr: stderr}}
  end

  defp extract_tool_exec(_), do: :none
end
