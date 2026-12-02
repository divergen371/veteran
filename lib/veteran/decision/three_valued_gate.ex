defmodule Veteran.Decision.ThreeValuedGate do
  @moduledoc """
  Stage 1 deterministic 3-valued logic gate `Permit(p, x)`.

  Evaluates typed `applicability_rules` against `context_features` using
  `feature_vocabulary` with zero LLM tokens:

  - Any failed `:required` rule (`:false`) or triggered `:except` rule (`:true`)
    yields `:deny` (`:not_applicable`).
  - Otherwise, any `:unknown` rule (missing feature, `epistemic: :unknown`,
    `nil` value, missing vocabulary, or type/operator mismatch) yields `:review`
    (`:insufficient_evidence`).
  - Only when all `:required` rules evaluate to `:true` and all `:except` rules
    evaluate to `:false` does the gate yield `:eligible`.

  Matches `formal/tla/ThreeValuedDecisionGate.tla` (`Permit(rV, eV)`).
  """

  alias Veteran.Decision.{ApplicabilityRule, ContextFeature, FeatureVocabulary}

  @type truth_value :: :true | :false | :unknown
  @type gate_status :: :eligible | :review | :deny
  @type feature_effect :: :supports_apply | :blocks_apply | :forces_abstain | :neutral

  defmodule RuleEvaluation do
    @moduledoc false
    @type t :: %__MODULE__{
            rule_id: String.t() | nil,
            feature_key: String.t(),
            vocabulary_version: pos_integer(),
            polarity: ApplicabilityRule.polarity() | term(),
            operator: ApplicabilityRule.operator() | term(),
            criticality: ApplicabilityRule.criticality(),
            truth_value: Veteran.Decision.ThreeValuedGate.truth_value(),
            effect: Veteran.Decision.ThreeValuedGate.feature_effect(),
            reason: atom()
          }

    @enforce_keys [
      :feature_key,
      :vocabulary_version,
      :polarity,
      :operator,
      :criticality,
      :truth_value,
      :effect,
      :reason
    ]
    defstruct [
      :rule_id,
      :feature_key,
      :vocabulary_version,
      :polarity,
      :operator,
      :criticality,
      :truth_value,
      :effect,
      :reason
    ]
  end

  defmodule GateResult do
    @moduledoc false
    @type t :: %__MODULE__{
            status: Veteran.Decision.ThreeValuedGate.gate_status(),
            rule_evaluations: [RuleEvaluation.t()],
            decision_features: [
              %{
                feature_key: String.t(),
                effect: Veteran.Decision.ThreeValuedGate.feature_effect(),
                reason: String.t()
              }
            ]
          }

    @enforce_keys [:status, :rule_evaluations, :decision_features]
    defstruct [:status, :rule_evaluations, :decision_features]
  end

  @doc """
  Evaluates a list of `ApplicabilityRule` structs against `ContextFeature` observations
  and `FeatureVocabulary` definitions.
  """
  @spec evaluate(
          [ApplicabilityRule.t()],
          [ContextFeature.t()] | %{{String.t(), pos_integer()} => ContextFeature.t()},
          [FeatureVocabulary.t()] | %{{String.t(), pos_integer()} => FeatureVocabulary.t()}
        ) :: GateResult.t()
  def evaluate(rules, features, vocabularies) when is_list(rules) do
    feature_map = index_by_key(features, &ContextFeature.key/1)
    vocab_map = index_by_key(vocabularies, &FeatureVocabulary.key/1)

    evaluations =
      Enum.map(rules, fn %ApplicabilityRule{} = rule ->
        key = ApplicabilityRule.key(rule)
        evaluate_rule(rule, Map.get(feature_map, key), Map.get(vocab_map, key))
      end)

    status = aggregate_status(evaluations)
    decision_features = build_decision_features(evaluations)

    %GateResult{
      status: status,
      rule_evaluations: evaluations,
      decision_features: decision_features
    }
  end

  @doc """
  Evaluates a single `ApplicabilityRule` against an optional `ContextFeature` and `FeatureVocabulary`.
  """
  @spec evaluate_rule(
          ApplicabilityRule.t(),
          ContextFeature.t() | nil,
          FeatureVocabulary.t() | nil
        ) :: RuleEvaluation.t()
  def evaluate_rule(%ApplicabilityRule{} = rule, feature, vocab) do
    {truth, reason} =
      if rule.polarity in [:required, :except] do
        eval_truth(rule, feature, vocab)
      else
        {:unknown, :unsupported_polarity}
      end

    effect = effect_for(rule.polarity, truth)

    %RuleEvaluation{
      rule_id: rule.id,
      feature_key: rule.feature_key,
      vocabulary_version: rule.vocabulary_version,
      polarity: rule.polarity,
      operator: rule.operator,
      criticality: rule.criticality,
      truth_value: truth,
      effect: effect,
      reason: reason
    }
  end

  defp eval_truth(_rule, _feature, :duplicate), do: {:unknown, :duplicate_vocabulary}

  defp eval_truth(_rule, _feature, nil), do: {:unknown, :vocabulary_missing}

  defp eval_truth(_rule, :duplicate, _vocab), do: {:unknown, :duplicate_feature}

  defp eval_truth(_rule, nil, _vocab), do: {:unknown, :feature_missing}

  defp eval_truth(_rule, %ContextFeature{epistemic: :unknown}, _vocab),
    do: {:unknown, :feature_unknown}

  defp eval_truth(_rule, %ContextFeature{value: nil}, _vocab),
    do: {:unknown, :feature_value_nil}

  defp eval_truth(%ApplicabilityRule{} = rule, %ContextFeature{} = feature, %FeatureVocabulary{} = vocab) do
    cond do
      not ContextFeature.invariant_valid?(feature) ->
        {:unknown, :feature_invariant_violation}

      not FeatureVocabulary.matches_type?(vocab.value_type, feature.value) ->
        {:unknown, :feature_type_mismatch}

      true ->
        apply_operator(rule.operator, vocab.value_type, feature.value, rule.expected_value)
    end
  end

  defp apply_operator(:exists, _value_type, _actual, expected) when is_boolean(expected) do
    if expected, do: {:true, :matched}, else: {:false, :not_matched}
  end

  defp apply_operator(:exists, _value_type, _actual, _expected),
    do: {:unknown, :invalid_expected_value}

  defp apply_operator(:eq, value_type, actual, expected) do
    if FeatureVocabulary.matches_type?(value_type, expected) do
      if value_eq?(value_type, actual, expected),
        do: {:true, :matched},
        else: {:false, :not_matched}
    else
      {:unknown, :expected_type_mismatch}
    end
  end

  defp apply_operator(:neq, value_type, actual, expected) do
    case apply_operator(:eq, value_type, actual, expected) do
      {:true, :matched} -> {:false, :not_matched}
      {:false, :not_matched} -> {:true, :matched}
      other -> other
    end
  end

  defp apply_operator(:in, value_type, actual, expected) when is_list(expected) do
    if Enum.all?(expected, &FeatureVocabulary.matches_type?(value_type, &1)) do
      if Enum.any?(expected, &value_eq?(value_type, actual, &1)),
        do: {:true, :matched},
        else: {:false, :not_matched}
    else
      {:unknown, :expected_type_mismatch}
    end
  end

  defp apply_operator(:in, _value_type, _actual, _expected),
    do: {:unknown, :invalid_expected_value}

  defp apply_operator(:gte, value_type, actual, expected) when value_type in [:integer, :number] do
    if FeatureVocabulary.matches_type?(value_type, expected) do
      if actual >= expected, do: {:true, :matched}, else: {:false, :not_matched}
    else
      {:unknown, :expected_type_mismatch}
    end
  end

  defp apply_operator(:gte, _value_type, _actual, _expected),
    do: {:unknown, :unsupported_operator_for_type}

  defp apply_operator(:lte, value_type, actual, expected) when value_type in [:integer, :number] do
    if FeatureVocabulary.matches_type?(value_type, expected) do
      if actual <= expected, do: {:true, :matched}, else: {:false, :not_matched}
    else
      {:unknown, :expected_type_mismatch}
    end
  end

  defp apply_operator(:lte, _value_type, _actual, _expected),
    do: {:unknown, :unsupported_operator_for_type}

  defp apply_operator(_op, _value_type, _actual, _expected),
    do: {:unknown, :unsupported_operator}

  defp value_eq?(:number, a, b), do: a == b
  defp value_eq?(_type, a, b), do: a === b

  defp effect_for(:required, :true), do: :supports_apply
  defp effect_for(:required, :false), do: :blocks_apply
  defp effect_for(:required, :unknown), do: :forces_abstain
  defp effect_for(:except, :true), do: :blocks_apply
  defp effect_for(:except, :false), do: :supports_apply
  defp effect_for(:except, :unknown), do: :forces_abstain
  defp effect_for(_invalid_polarity, _truth), do: :forces_abstain

  defp aggregate_status(evaluations) do
    cond do
      Enum.any?(evaluations, &(&1.effect == :blocks_apply)) -> :deny
      Enum.any?(evaluations, &(&1.effect == :forces_abstain)) -> :review
      true -> :eligible
    end
  end

  # When multiple rules reference the same feature_key, preserve the strictest effect:
  # blocks_apply > forces_abstain > supports_apply > neutral.
  defp build_decision_features(evaluations) do
    evaluations
    |> Enum.group_by(& &1.feature_key)
    |> Enum.map(fn {feature_key, evals} ->
      strictest = Enum.max_by(evals, &effect_rank(&1.effect))

      %{
        feature_key: feature_key,
        effect: strictest.effect,
        reason: Atom.to_string(strictest.reason)
      }
    end)
    |> Enum.sort_by(& &1.feature_key)
  end

  defp effect_rank(:blocks_apply), do: 3
  defp effect_rank(:forces_abstain), do: 2
  defp effect_rank(:supports_apply), do: 1
  defp effect_rank(:neutral), do: 0

  defp index_by_key(map, _key_fn) when is_map(map), do: map

  defp index_by_key(list, key_fn) when is_list(list) do
    Enum.reduce(list, %{}, fn item, acc ->
      key = key_fn.(item)

      if Map.has_key?(acc, key) do
        Map.put(acc, key, :duplicate)
      else
        Map.put(acc, key, item)
      end
    end)
  end
end
