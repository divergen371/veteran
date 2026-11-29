defmodule Veteran.Ingestion.NoiseFilter do
  @moduledoc """
  Classifies tool execution outputs to separate exploratory command false-error noise
  (e.g., `grep`/`rg` returning exit 1 on no match, `ls`/`find` probing optional paths,
  `which`/`command -v` checks) from real operational failures (REQ-01 / TASK-9).
  """

  @exploratory_prefixes [
    "rg ",
    "grep ",
    "egrep ",
    "fgrep ",
    "find ",
    "fd ",
    "ls ",
    "which ",
    "command -v ",
    "test ",
    "[ "
  ]

  @shell_control_pattern ~r/(\||&&|\|\||;|\n|`|\$\()/
  @side_effect_flags ~r/(?:^|\s)(?:-delete|-exec|-execdir|-x|-X)(?:\s|$)/

  @type classification :: :ok | :false_error_noise | :real_failure | :unknown

  @doc """
  Classifies a tool execution record map containing `:command`, `:exit_code`, and optional `:stderr`.
  Never coerces missing exit_code into `:ok`.
  """
  @spec classify(map()) :: classification()
  def classify(%{exit_code: 0}), do: :ok
  def classify(%{exit_code: nil}), do: :unknown

  def classify(%{exit_code: code, command: cmd} = record)
      when is_integer(code) and code != 0 and is_binary(cmd) do
    trimmed = String.trim(cmd)
    stderr = normalize_stderr(Map.get(record, :stderr))

    cond do
      not exploratory_command?(trimmed) ->
        :real_failure

      code == 1 and stderr == "" ->
        :false_error_noise

      code in [1, 2] and (String.starts_with?(trimmed, "ls ") or String.starts_with?(trimmed, "find ")) and
          String.contains?(stderr, "no such file or directory") and
          not fatal_stderr?(stderr) ->
        :false_error_noise

      true ->
        :real_failure
    end
  end

  def classify(%{exit_code: code}) when is_integer(code) and code != 0, do: :real_failure
  def classify(_), do: :unknown

  defp exploratory_command?(cmd) do
    Enum.any?(@exploratory_prefixes, &String.starts_with?(cmd, &1)) and
      not Regex.match?(@shell_control_pattern, cmd) and
      not Regex.match?(@side_effect_flags, cmd)
  end

  defp normalize_stderr(s) when is_binary(s), do: s |> String.trim() |> String.downcase()
  defp normalize_stderr(_), do: ""

  defp fatal_stderr?(stderr) do
    String.contains?(stderr, "permission denied") or
      String.contains?(stderr, "segmentation fault") or
      String.contains?(stderr, "panic:") or
      String.contains?(stderr, "illegal option") or
      String.contains?(stderr, "invalid option")
  end
end
