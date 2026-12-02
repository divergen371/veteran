defmodule Veteran.Decision.FeatureVocabulary do
  @moduledoc """
  Typed feature definition corresponding to `app.feature_vocabulary`.
  """

  @type value_type :: :boolean | :integer | :number | :string | :object

  @type t :: %__MODULE__{
          feature_key: String.t(),
          vocabulary_version: pos_integer(),
          value_type: value_type(),
          description: String.t() | nil,
          unit: String.t() | nil
        }

  @enforce_keys [:feature_key, :vocabulary_version, :value_type]
  defstruct [:feature_key, :vocabulary_version, :value_type, :description, :unit]

  @valid_types [:boolean, :integer, :number, :string, :object]

  @spec valid_type?(term()) :: boolean()
  def valid_type?(type), do: type in @valid_types

  @spec matches_type?(value_type(), term()) :: boolean()
  def matches_type?(:boolean, value), do: is_boolean(value)
  def matches_type?(:integer, value), do: is_integer(value)
  def matches_type?(:number, value), do: is_integer(value) or is_float(value)
  def matches_type?(:string, value), do: is_binary(value)
  def matches_type?(:object, value), do: is_map(value)
  def matches_type?(_, _), do: false

  @spec key(t()) :: {String.t(), pos_integer()}
  def key(%__MODULE__{feature_key: k, vocabulary_version: v}), do: {k, v}
end
