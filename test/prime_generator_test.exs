defmodule PrimeGeneratorTest do
  use ExUnit.Case
  doctest PrimeGenerator

  test "generated prime does not any any proper divisors" do
    quantity = :rand.uniform(1_000)
    prime = PrimeGenerator.gen_prime(quantity)
    # only 1 and ^prime should divide prime
    assert 1..prime |> Enum.filter(&(rem(prime, &1) == 0)) == [1, prime]
  end

  test "large prime generations do not take long" do
    idx = :rand.uniform(Bitwise.<<<(1, 64))
    prime = PrimeGenerator.gen_prime(idx)

    divisor_candidates = for _ <- 1..1000, do: 1 + :rand.uniform(prime - 2)

    assert divisor_candidates |> Enum.filter(&(rem(prime, &1) == 0)) == []
  end
end
