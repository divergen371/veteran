defmodule Veteran.Decision.ApplicabilityRule do
  @moduledoc """
  Typed applicability condition corresponding to `app.applicability_rules`.
  """

  @type polarity :: :required | :except
  @type operator :: :eq | :neq | :in | :gte | :lte | :exists
  @type criticality :: :hard | :advisory

  @type t :: %__MODULE__{
          id: String.t() | nil,
          feature_key: String.t(),
          vocabulary_version: pos_integer(),
          polarity: polarity(),
          operator: operator(),
          expected_value: term(),
          criticality: criticality(),
          source_evidence_id: String.t() | nil
        }

  @enforce_keys [:feature_key, :vocabulary_version, :polarity, :operator, :expected_value]
  defstruct [
    :id,
    :feature_key,
    :vocabulary_version,
    :polarity,
    :operator,
    :expected_value,
    :source_evidence_id,
    criticality: :hard
  ]

  @spec key(t()) :: {String.t(), pos_integer()}
  def key(%__MODULE__{feature_key: k, vocabulary_version: v}), do: {k, v}
end
