defmodule KeyHandler do
  @enforce_keys [:generator, :public, :private]
  defstruct [:generator, :public, :private]

  @prime_size Bitwise.<<<(1, 64)

  def new() do
    prime = PrimeGenerator.gen_prime(:rand.uniform(@prime_size))
    generator = :rand.uniform(prime)
    new(prime, generator)
  end

  def new(prime, generator) do
    private = :rand.uniform(prime - 1)
    public = Utils.pow_mod(generator, private, prime)

    %__MODULE__{
      generator: %{generator: generator, prime: prime},
      public: public,
      private: private
    }
  end
end
