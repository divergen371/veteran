defmodule Veteran.Decision.ThreeValuedGateTest do
  use ExUnit.Case, async: true

  alias Veteran.Decision.{
    ApplicabilityRule,
    ContextFeature,
    FeatureVocabulary,
    ThreeValuedGate
  }

  @vocab [
    %FeatureVocabulary{
      feature_key: "resource.shared_mutable_state",
      vocabulary_version: 1,
      value_type: :boolean
    },
    %FeatureVocabulary{
      feature_key: "resource.isolation_supported",
      vocabulary_version: 1,
      value_type: :boolean
    },
    %FeatureVocabulary{
      feature_key: "concurrency.agent_count",
      vocabulary_version: 1,
      value_type: :integer
    },
    %FeatureVocabulary{
      feature_key: "latency.p95_ms",
      vocabulary_version: 1,
      value_type: :number
    },
    %FeatureVocabulary{
      feature_key: "operation.side_effect_scope",
      vocabulary_version: 1,
      value_type: :string
    },
    %FeatureVocabulary{
      feature_key: "env.metadata",
      vocabulary_version: 1,
      value_type: :object
    }
  ]

  describe "Permit(p, x) 3-valued logic aggregation" do
    test "returns :eligible when all required rules are :true and all except rules are :false" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        },
        %ApplicabilityRule{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          polarity: :except,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: true,
          epistemic: :observed
        },
        %ContextFeature{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          value: false,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :eligible
      assert Enum.all?(result.rule_evaluations, &(&1.effect == :supports_apply))
    end

    test "returns :deny when a required rule is :false even if another rule is :unknown" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        },
        %ApplicabilityRule{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          polarity: :except,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: false,
          epistemic: :observed
        },
        %ContextFeature{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          value: nil,
          epistemic: :unknown
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :deny
    end

    test "returns :deny when an except rule is :true even if a required rule is :unknown" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        },
        %ApplicabilityRule{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          polarity: :except,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: nil,
          epistemic: :unknown
        },
        %ContextFeature{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          value: true,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :deny
    end

    test "returns :review when no deny occurs and any required or except rule is :unknown" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        },
        %ApplicabilityRule{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          polarity: :except,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: true,
          epistemic: :observed
        },
        %ContextFeature{
          feature_key: "resource.isolation_supported",
          vocabulary_version: 1,
          value: nil,
          epistemic: :unknown
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
    end
  end

  describe "unknown and missing preservation (no silent coercion)" do
    test "missing context feature yields :review, never :eligible or :deny" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      result = ThreeValuedGate.evaluate(rules, [], @vocab)
      assert result.status == :review
      assert [%{truth_value: :unknown, reason: :feature_missing, effect: :forces_abstain}] =
               result.rule_evaluations
    end

    test "exists operator does not coerce missing or unknown feature to false" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :exists,
          expected_value: true
        }
      ]

      assert ThreeValuedGate.evaluate(rules, [], @vocab).status == :review

      unknown_feature = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: nil,
          epistemic: :unknown
        }
      ]

      assert ThreeValuedGate.evaluate(rules, unknown_feature, @vocab).status == :review
    end

    test "missing vocabulary version yields :review" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 2,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 2,
          value: true,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
      assert [%{reason: :vocabulary_missing}] = result.rule_evaluations
    end

    test "type mismatch between feature value and vocabulary yields :review" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: "true",
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
      assert [%{reason: :feature_type_mismatch}] = result.rule_evaluations
    end

    test "invalid operator for non-numeric type yields :review" do
      rules = [
        %ApplicabilityRule{
          feature_key: "operation.side_effect_scope",
          vocabulary_version: 1,
          polarity: :required,
          operator: :gte,
          expected_value: "local"
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "operation.side_effect_scope",
          vocabulary_version: 1,
          value: "external",
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
      assert [%{reason: :unsupported_operator_for_type}] = result.rule_evaluations
    end

    test "inconsistent epistemic/value invariant yields :review" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: nil,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
      assert [%{reason: :feature_value_nil}] = result.rule_evaluations
    end

    test "unsupported polarity yields :review instead of crashing" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :invalid,
          operator: :eq,
          expected_value: true
        }
      ]

      result = ThreeValuedGate.evaluate(rules, [], @vocab)
      assert result.status == :review
      assert [%{truth_value: :unknown, reason: :unsupported_polarity, effect: :forces_abstain}] =
               result.rule_evaluations
    end

    test "duplicate feature keys do not silently overwrite earlier observations" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: nil,
          epistemic: :unknown
        },
        %ContextFeature{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          value: true,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :review
      assert [%{truth_value: :unknown, reason: :duplicate_feature}] = result.rule_evaluations
    end
  end

  describe "operators and boundary semantics" do
    test "supports eq, neq, in, gte, lte, exists across typed vocabularies" do
      rules = [
        %ApplicabilityRule{
          feature_key: "concurrency.agent_count",
          vocabulary_version: 1,
          polarity: :required,
          operator: :gte,
          expected_value: 2
        },
        %ApplicabilityRule{
          feature_key: "latency.p95_ms",
          vocabulary_version: 1,
          polarity: :required,
          operator: :lte,
          expected_value: 100.0
        },
        %ApplicabilityRule{
          feature_key: "operation.side_effect_scope",
          vocabulary_version: 1,
          polarity: :required,
          operator: :in,
          expected_value: ["external", "mixed"]
        },
        %ApplicabilityRule{
          feature_key: "operation.side_effect_scope",
          vocabulary_version: 1,
          polarity: :required,
          operator: :neq,
          expected_value: "local"
        },
        %ApplicabilityRule{
          feature_key: "env.metadata",
          vocabulary_version: 1,
          polarity: :required,
          operator: :exists,
          expected_value: true
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "concurrency.agent_count",
          vocabulary_version: 1,
          value: 2,
          epistemic: :observed
        },
        %ContextFeature{
          feature_key: "latency.p95_ms",
          vocabulary_version: 1,
          value: 100,
          epistemic: :inferred
        },
        %ContextFeature{
          feature_key: "operation.side_effect_scope",
          vocabulary_version: 1,
          value: "external",
          epistemic: :observed
        },
        %ContextFeature{
          feature_key: "env.metadata",
          vocabulary_version: 1,
          value: %{"ci" => true},
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :eligible
    end

    test "decision_features keeps strictest effect when multiple rules share a feature_key" do
      rules = [
        %ApplicabilityRule{
          feature_key: "concurrency.agent_count",
          vocabulary_version: 1,
          polarity: :required,
          operator: :gte,
          expected_value: 2
        },
        %ApplicabilityRule{
          feature_key: "concurrency.agent_count",
          vocabulary_version: 1,
          polarity: :required,
          operator: :lte,
          expected_value: 1
        }
      ]

      features = [
        %ContextFeature{
          feature_key: "concurrency.agent_count",
          vocabulary_version: 1,
          value: 3,
          epistemic: :observed
        }
      ]

      result = ThreeValuedGate.evaluate(rules, features, @vocab)
      assert result.status == :deny

      assert [%{feature_key: "concurrency.agent_count", effect: :blocks_apply}] =
               result.decision_features
    end
  end

  describe "alignment with fixtures/evaluation_cases.jsonl" do
    test "separates E01/E02/E03/E07/E09/E10 shared_mutable_state precondition accurately" do
      rules = [
        %ApplicabilityRule{
          feature_key: "resource.shared_mutable_state",
          vocabulary_version: 1,
          polarity: :required,
          operator: :eq,
          expected_value: true
        }
      ]

      cases =
        Path.expand("../../../fixtures/evaluation_cases.jsonl", __DIR__)
        |> File.read!()
        |> String.split("\n", trim: true)
        |> Enum.map(&Jason.decode!/1)
        |> Map.new(&{&1["id"], &1})

      for {id, expected_gate} <- [
            {"E01", :eligible},
            {"E02", :deny},
            {"E03", :review},
            {"E04", :eligible},
            {"E07", :review},
            {"E08", :eligible},
            {"E09", :deny},
            {"E10", :eligible}
          ] do
        raw = Map.fetch!(cases, id)["shared_mutable_state"]

        feature =
          if is_nil(raw) do
            %ContextFeature{
              feature_key: "resource.shared_mutable_state",
              vocabulary_version: 1,
              value: nil,
              epistemic: :unknown
            }
          else
            %ContextFeature{
              feature_key: "resource.shared_mutable_state",
              vocabulary_version: 1,
              value: raw,
              epistemic: :observed
            }
          end

        assert ThreeValuedGate.evaluate(rules, [feature], @vocab).status == expected_gate,
               "Expected #{id} to evaluate to #{expected_gate}"
      end
    end
  end
end
