defmodule EncryptionTest do
  use ExUnit.Case
  alias GroupDefinitions.PrimeFiniteSet

  test "encrypting data with number does not fail" do
    alice_key = PrimeFiniteSet.new()
    bob_key = PrimeFiniteSet.new(alice_key)
    %{prime: prime} = alice_key.generator
    message = :rand.uniform(prime)

    encrypted_message =
      Encryption.encrypt(message, alice_key, bob_key.public, :rand.uniform(prime))

    assert encrypted_message != message
    assert encrypted_message |> Encryption.decrypt(bob_key) == message
  end

  test "create Alice and Bob's keys that match" do
    alice_key = PrimeFiniteSet.new()
    bob_key = PrimeFiniteSet.new(alice_key)

    assert alice_key.generator == bob_key.generator
    assert alice_key.public != bob_key.public
    assert alice_key.private != bob_key.private
  end
end
