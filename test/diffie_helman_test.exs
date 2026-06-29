defmodule TestDiffieHelman do
  use ExUnit.Case
  alias GroupDefinitions.{BraidSet, PrimeFiniteSet}

  test "test Diffie-Helman key exchange with prime finite set" do
    alice = PrimeFiniteSet.new()
    bob = PrimeFiniteSet.new(alice)

    prime = alice.generator.prime

    alice_shared = PrimeFiniteSet.get_shared_secret(alice.private, bob.public, prime)
    bob_shared = PrimeFiniteSet.get_shared_secret(bob.private, alice.public, prime)

    assert alice_shared == bob_shared
  end

  test "test Diffie-Helman key exchange with braid set" do
    alice = BraidSet.new()
    bob = BraidSet.new(alice)

    alice_shared = BraidSet.get_shared_secret(alice.private, bob.public) |> Braid.permutation()
    bob_shared = BraidSet.get_shared_secret(bob.private, alice.public) |> Braid.permutation()

    assert alice_shared == bob_shared
  end
end
