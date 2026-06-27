defmodule KeyHandler do
  @enforce_keys [:prime, :generator, :public, :private]
  defstruct [:prime, :generator, :public, :private]

  @prime_size Bitwise.<<<(1, 64)

  def new() do
    prime = PrimeGenerator.gen_prime(:rand.uniform(@prime_size))
    generator = :rand.uniform(prime)
    new(prime, generator)
  end

  defp new(prime, generator) do
    private = :rand.uniform(prime - 1)
    public = Integer.pow(generator, private) |> rem(prime)

    %__MODULE__{
      prime: prime,
      generator: generator,
      public: public,
      private: private
    }
  end
end
