defmodule BraidEncryption do
  @moduledoc """
  ElGamal-style encryption over the Ko–Lee braid key exchange (`GroupDefinitions.BraidSet`).

  The sender derives a shared braid element from its own secret and the
  recipient's public key, turns it into key material, and XORs the message with
  it. The ciphertext carries the sender's public key so the recipient can
  reconstruct the same shared element and recover the message.

  Key material is derived from the *permutation* of the shared braid (its image
  in `S_n`), which is a canonical invariant — see `Braid.permutation/1`. This
  makes the scheme round-trip reliably; it is a learning demo, not a secure
  primitive (the permutation only takes `n!` values).
  """
  alias GroupDefinitions.{BraidSet, Definition}

  def encrypt(message, sender, target_public, opts \\ [])

  def encrypt(binary_message, sender, target_public, opts) when is_binary(binary_message) do
    <<message::128>> = binary_message
    encrypt(message, sender, target_public, opts)
  end

  def encrypt(message, %Definition{} = sender, target_public, opts) when is_number(message) do
    shared = BraidSet.get_shared_secret(sender.private, target_public)
    c2 = Bitwise.bxor(message, key_material(shared, opts))
    {sender.public, c2}
  end

  def decrypt({c1, c2}, %Definition{} = receiver, opts \\ []) do
    shared = BraidSet.get_shared_secret(receiver.private, c1)
    Bitwise.bxor(c2, key_material(shared, opts))
  end

  defp key_material(shared, opts) do
    hash_option = Keyword.get(opts, :hash_option, :md5)

    shared_permutation =
      shared
      |> Braid.permutation()
      |> :erlang.term_to_binary()

    :crypto.hash(hash_option, shared_permutation)
    |> :binary.decode_unsigned()
  end
end
