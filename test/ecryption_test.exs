defmodule EncryptionTest do
  use ExUnit.Case

  test "encrypting data with number does not fail" do
    alice_key = KeyHandler.new()
    bob_key = KeyHandler.new(alice_key.prime, alice_key.generator)
    message = :rand.uniform(alice_key.prime)

    encrypted_message =
      Encryption.encrypt(message, alice_key, bob_key.public, :rand.uniform(alice_key.prime))

    assert encrypted_message != message
    assert encrypted_message |> Encryption.decrypt(bob_key) == message
  end
end
