defmodule Veteran.ContractValidator do
  @moduledoc """
  Static contract checks ported from the legacy Python starter validator.
  Verifies JSON Schema fixtures, evaluation_cases.jsonl, project skills metadata/links,
  and required core documents without any Python dependency.
  """

  @expected_labels MapSet.new([
                     "applicable",
                     "not_applicable",
                     "insufficient_evidence",
                     "conflicting_evidence",
                     "out_of_scope"
                   ])

  @sample_pairs [
    {"context-snapshot.schema.json", "context_snapshot.json"},
    {"context-manifest.schema.json", "context_manifest.json"},
    {"knowledge-proposal.schema.json", "knowledge_proposal.json"}
  ]

  @required_files [
    "AGENT.md",
    "AGENTS.md",
    "docs/THEORY_AND_MATH.md",
    "docs/DATA_MODEL.md",
    "database/migrations/0001_core.sql"
  ]

  @spec validate(String.t()) :: [String.t()]
  def validate(root \\ File.cwd!()) do
    []
    |> Kernel.++(validate_schemas(root))
    |> Kernel.++(validate_evaluations(root))
    |> Kernel.++(validate_skills(root))
    |> Kernel.++(validate_required_files(root))
  end

  @spec validate_sample(String.t(), String.t(), map()) :: :ok | {:error, term()}
  def validate_sample(root, schema_file, sample) do
    schema_path = Path.join([root, "schemas", schema_file])
    schema = schema_path |> File.read!() |> Jason.decode!()
    compiled = JSV.build!(schema, formats: true)

    case JSV.validate(sample, compiled) do
      {:ok, _} -> :ok
      {:error, err} -> {:error, err}
    end
  end

  defp validate_schemas(root) do
    Enum.flat_map(@sample_pairs, fn {schema_file, fixture_file} ->
      try do
        sample =
          Path.join([root, "fixtures", fixture_file])
          |> File.read!()
          |> Jason.decode!()

        case validate_sample(root, schema_file, sample) do
          :ok -> []
          {:error, err} -> ["#{fixture_file}: #{inspect(JSV.normalize_error(err))}"]
        end
      rescue
        e -> ["#{fixture_file}: #{Exception.message(e)}"]
      end
    end)
  end

  defp validate_evaluations(root) do
    eval_path = Path.join([root, "fixtures", "evaluation_cases.jsonl"])

    lines =
      eval_path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.with_index(1)

    {errors, _ids, seen} =
      Enum.reduce(lines, {[], MapSet.new(), MapSet.new()}, fn {line, num}, {errs, ids, seen} ->
        case Jason.decode(line) do
          {:ok, item} when is_map(item) ->
            required_keys = ["id", "source_domain", "target_domain", "expected", "reason"]

            errs =
              if Enum.all?(required_keys, &Map.has_key?(item, &1)) do
                errs
              else
                ["evaluation line #{num}: missing required keys" | errs]
              end

            id = item["id"]

            errs =
              if MapSet.member?(ids, id) do
                ["evaluation line #{num}: duplicate ID #{id}" | errs]
              else
                errs
              end

            exp = item["expected"]

            errs =
              if MapSet.member?(@expected_labels, exp) do
                errs
              else
                ["evaluation line #{num}: unexpected expected result #{inspect(exp)}" | errs]
              end

            {errs, MapSet.put(ids, id), MapSet.put(seen, exp)}

          {:ok, _} ->
            {["evaluation line #{num}: expected JSON object" | errs], ids, seen}

          {:error, reason} ->
            {["evaluation line #{num}: #{Exception.message(reason)}" | errs], ids, seen}
        end
      end)

    missing = MapSet.difference(@expected_labels, seen)

    errors =
      if MapSet.size(missing) > 0 do
        ["evaluation fixtures missing result classes: #{inspect(Enum.sort(missing))}" | errors]
      else
        errors
      end

    Enum.reverse(errors)
  end

  defp validate_skills(root) do
    skill_paths =
      Path.join([root, ".agents", "skills", "*", "SKILL.md"])
      |> Path.wildcard()
      |> Enum.sort()

    if skill_paths == [] do
      ["No project skills found"]
    else
      Enum.flat_map(skill_paths, &validate_skill_file/1)
    end
  end

  defp validate_skill_file(path) do
    content = File.read!(path)

    case Regex.run(~r/\A---\n(.*?)\n---\n/s, content) do
      [_, frontmatter] ->
        metadata =
          Regex.scan(~r/^(name|description):\s*(.+)$/m, frontmatter)
          |> Map.new(fn [_, k, v] -> {k, String.trim(v)} end)

        name = Map.get(metadata, "name", "")
        desc = Map.get(metadata, "description", "")
        parent_name = path |> Path.dirname() |> Path.basename()

        errs = []

        errs =
          if name != parent_name or not Regex.match?(~r/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, name) do
            ["#{path}: invalid or mismatched skill name" | errs]
          else
            errs
          end

        errs =
          if String.length(name) > 64 or String.length(desc) < 1 or String.length(desc) > 1024 do
            ["#{path}: metadata length exceeds Agent Skills limits" | errs]
          else
            errs
          end

        link_errs =
          Regex.scan(~r/`(\.\.\/\.\.\/\.\.\/[^`]+)`/, content)
          |> Enum.flat_map(fn [_, relative] ->
            target = Path.expand(relative, Path.dirname(path))
            if File.exists?(target), do: [], else: ["#{path}: referenced path does not exist: #{relative}"]
          end)

        Enum.reverse(errs) ++ link_errs

      nil ->
        ["#{path}: missing YAML frontmatter"]
    end
  end

  defp validate_required_files(root) do
    Enum.flat_map(@required_files, fn rel ->
      if File.exists?(Path.join(root, rel)), do: [], else: ["Missing file: #{rel}"]
    end)
  end
end
