defmodule EncryptionTest do
  use ExUnit.Case

  test "encrypting data with number does not fail" do
    alice_key = KeyHandler.new()
    %{prime: prime, generator: generator} = alice_key.generator
    bob_key = KeyHandler.new(prime, generator)
    message = :rand.uniform(prime)

    encrypted_message =
      Encryption.encrypt(message, alice_key, bob_key.public, :rand.uniform(prime))

    assert encrypted_message != message
    assert encrypted_message |> Encryption.decrypt(bob_key) == message
  end
end
