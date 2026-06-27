defmodule GroupDefinitions.PrimeFiniteSet do
     @behaviour GroupDefinitions.Definition

  @impl true
  def apply(base, exp, prime, _ \\ []), do: Utils.pow_mod(base, exp, prime)

  @impl true
  def apply_inverse(base, exp, prime, _ \\ []),
    do: Utils.pow_mod(base, exp, prime) |> Utils.modular_inverse(prime)
end
