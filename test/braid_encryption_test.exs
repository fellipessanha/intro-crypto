defmodule BraidEncryptionTest do
  use ExUnit.Case
  alias GroupDefinitions.BraidSet

  defp key_pair do
    alice = BraidSet.new()
    bob = BraidSet.new(alice)
    {alice, bob}
  end

  test "encrypt/decrypt round-trips a numeric message" do
    {alice, bob} = key_pair()
    message = :rand.uniform(2 ** 128) - 1

    {c1, c2} = BraidEncryption.encrypt(message, alice, bob.public)

    assert c2 != message
    assert BraidEncryption.decrypt({c1, c2}, bob) == message
  end

  test "encrypt/decrypt round-trips a 16-byte binary message" do
    {alice, bob} = key_pair()
    message = :crypto.strong_rand_bytes(16)
    <<expected::128>> = message

    {c1, c2} = BraidEncryption.encrypt(message, alice, bob.public)

    assert BraidEncryption.decrypt({c1, c2}, bob) == expected
  end

  test "decryption works in both directions" do
    {alice, bob} = key_pair()
    message = 123_456_789

    {c1, c2} = BraidEncryption.encrypt(message, bob, alice.public)

    assert BraidEncryption.decrypt({c1, c2}, alice) == message
  end

  test "both parties derive the same shared secret permutation" do
    {alice, bob} = key_pair()

    alice_shared = BraidSet.get_shared_secret(alice.private, bob.public)
    bob_shared = BraidSet.get_shared_secret(bob.private, alice.public)

    assert Braid.permutation(alice_shared) == Braid.permutation(bob_shared)
  end

  test "the chosen hash_option still round-trips" do
    {alice, bob} = key_pair()
    message = :rand.uniform(2 ** 128) - 1
    opts = [hash_option: :sha256]

    {c1, c2} = BraidEncryption.encrypt(message, alice, bob.public, opts)

    assert BraidEncryption.decrypt({c1, c2}, bob, opts) == message
  end

  test "different messages produce different ciphertext bodies" do
    {alice, bob} = key_pair()

    {_, c2_a} = BraidEncryption.encrypt(1, alice, bob.public)
    {_, c2_b} = BraidEncryption.encrypt(2, alice, bob.public)

    assert c2_a != c2_b
  end

  test "binary messages that are not 16 bytes raise" do
    {alice, bob} = key_pair()

    assert_raise MatchError, fn ->
      BraidEncryption.encrypt(<<1, 2, 3>>, alice, bob.public)
    end
  end
end
