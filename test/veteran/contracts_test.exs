defmodule Veteran.ContractsTest do
  use ExUnit.Case, async: true

  alias Veteran.ContractValidator

  @root File.cwd!()

  test "project static validation passes with zero errors" do
    assert ContractValidator.validate(@root) == []
  end

  test "unknown feature must have null value" do
    sample = load_fixture("context_snapshot.json")
    last_idx = length(sample["features"]) - 1

    altered =
      update_in(sample, ["features", Access.at(last_idx), "value"], fn _ -> true end)

    assert {:error, _} =
             ContractValidator.validate_sample(@root, "context-snapshot.schema.json", altered)
  end

  test "observed feature cannot have null value" do
    sample = load_fixture("context_snapshot.json")

    altered =
      update_in(sample, ["features", Access.at(0), "value"], fn _ -> nil end)

    assert {:error, _} =
             ContractValidator.validate_sample(@root, "context-snapshot.schema.json", altered)
  end

  test "knowledge proposal cannot auto-promote" do
    sample = load_fixture("knowledge_proposal.json")
    altered = Map.put(sample, "status", "promoted")

    assert {:error, _} =
             ContractValidator.validate_sample(@root, "knowledge-proposal.schema.json", altered)
  end

  test "evaluation_cases.jsonl includes cross-domain, boundary, noise, and revoked cases" do
    rows =
      Path.join([@root, "fixtures", "evaluation_cases.jsonl"])
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&Jason.decode!/1)

    assert length(rows) >= 12
    assert Enum.any?(rows, &(&1["target_domain"] != &1["source_domain"] and &1["expected"] == "applicable"))
    assert Enum.any?(rows, &(&1["expected"] == "not_applicable"))
    assert Enum.any?(rows, &(&1["expected"] == "insufficient_evidence"))
    assert Enum.any?(rows, &(&1["expected"] == "conflicting_evidence"))
    assert Enum.any?(rows, &(&1["expected"] == "out_of_scope"))
    assert Enum.any?(rows, &(&1["id"] == "E11" and &1["scenario"] == "exploration-false-error-noise"))
    assert Enum.any?(rows, &(&1["id"] == "E12" and &1["scenario"] == "revoked-distribution-stale"))
  end

  defp load_fixture(name) do
    Path.join([@root, "fixtures", name])
    |> File.read!()
    |> Jason.decode!()
  end
end
