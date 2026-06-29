defmodule GroupDefinitions.Definition do
  @moduledoc """
  Definition of a group that can be used in a cryptography operation.
  A group consists of a set of elements, and an operation that:
  is closed, has a neutral element, has an inverse for each element, and is associative.
  """
  @typedoc "denotes an element that must of the group's set"
  @type element :: term()

  @enforce_keys [:generator, :public, :private]
  defstruct [:generator, :public, :private]

  @callback new(input :: list()) :: __MODULE__

  @callback apply_operation(
              left :: element(),
              right :: element(),
              opts :: list()
            ) ::
              element()

  @callback apply_inverse(
              left :: element(),
              right :: element(),
              opts :: list()
            ) ::
              element()
end
