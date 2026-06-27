defmodule UtilsTest do
  use ExUnit.Case
  @prime_seed 1234

  test "assert inverse_modulus is inverse in specific field" do
    prime_idx = :rand.uniform(@prime_seed)
    prime = PrimeGenerator.gen_prime(prime_idx)

    reference = :rand.uniform(prime)
    inverse = Utils.modular_inverse(reference, prime)

    assert (reference * inverse) |> rem(prime) == 1
  end
end
