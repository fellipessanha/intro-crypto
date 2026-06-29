defmodule GroupDefinitions.PrimeFiniteSet do
  @behaviour GroupDefinitions.Definition

  @enforce_keys [:generator, :public, :private]
  defstruct [:generator, :public, :private]

  @prime_size Bitwise.<<<(1, 64)

  @impl true
  def new(opts \\ [])

  def new(%__MODULE__{generator: %{prime: prime, generator: generator}}),
    do: new(generator: generator, prime: prime)

  def new(input) do
    prime =
      Keyword.get(input, :prime, @prime_size |> :rand.uniform() |> PrimeGenerator.gen_prime())

    generator = Keyword.get(input, :generator, :rand.uniform(prime))
    new(prime, generator)
  end

  defp new(prime, generator) do
    private = :rand.uniform(prime - 1)
    public = apply_operation(generator, private, prime: prime)

    %__MODULE__{
      generator: %{generator: generator, prime: prime},
      public: public,
      private: private
    }
  end

  @impl true
  def apply_operation(base, exp, prime: prime), do: Utils.pow_mod(base, exp, prime)

  @impl true
  def apply_inverse(base, exp, prime: prime),
    do: Utils.pow_mod(base, exp, prime) |> Utils.modular_inverse(prime)

  def get_shared_secret(private, public, prime) do
    apply_operation(public, private, prime: prime)
  end
end
