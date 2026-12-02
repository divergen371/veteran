defmodule Veteran.Decision.ContextFeature do
  @moduledoc """
  Typed context feature observation corresponding to `app.context_features`.

  Preserves the DB invariant: `epistemic == :unknown` iff `value == nil`.
  """

  @type epistemic :: :observed | :inferred | :hypothesized | :unknown

  @type t :: %__MODULE__{
          feature_key: String.t(),
          vocabulary_version: pos_integer(),
          value: term(),
          epistemic: epistemic(),
          source_kind: String.t() | nil,
          evidence_id: String.t() | nil
        }

  @enforce_keys [:feature_key, :vocabulary_version, :epistemic]
  defstruct [:feature_key, :vocabulary_version, :value, :epistemic, :source_kind, :evidence_id]

  @valid_epistemics [:observed, :inferred, :hypothesized, :unknown]

  @spec key(t()) :: {String.t(), pos_integer()}
  def key(%__MODULE__{feature_key: k, vocabulary_version: v}), do: {k, v}

  @spec known_value?(t()) :: boolean()
  def known_value?(%__MODULE__{epistemic: epistemic, value: value})
      when epistemic in [:observed, :inferred, :hypothesized] and not is_nil(value),
      do: true

  def known_value?(_), do: false

  @spec invariant_valid?(t()) :: boolean()
  def invariant_valid?(%__MODULE__{epistemic: epistemic, value: value})
      when epistemic in @valid_epistemics do
    (epistemic == :unknown) == is_nil(value)
  end

  def invariant_valid?(_), do: false
end
