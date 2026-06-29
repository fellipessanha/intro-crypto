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

  ## Signatures

  `sign/3` and `verify/3` are a non-interactive Fiat–Shamir signature over the
  *conjugacy* sigma-protocol: a proof that the signer knows the secret braid `s`
  behind its public key `public = s·base·s⁻¹` (the same hardness the Ko–Lee
  exchange leans on). The prime ElGamal signature has no braid analog — braids
  have no exponentiation or discrete log — so this proves knowledge of the
  conjugator instead of solving for a `{r, s}` pair.

  Each of `rounds` rounds commits `C = r·public·r⁻¹` for a fresh random `r`, then
  reveals either `r` or `z = r·s` depending on a challenge bit derived from
  `hash(message ‖ permutations(C))`. The verifier rebuilds each commitment and
  re-derives the bits.

  Like the encryption above, verification compares *permutations*, not braid words
  (which have no canonical form). That collapses real soundness from the braid
  group down to `S_n`, where conjugacy is trivial — so a forger needs only a
  conjugating permutation, not the secret braid. Again: a learning demo, not a
  secure primitive.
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

  @default_rounds 32

  def sign(message, signer, opts \\ [])

  def sign(message, %Definition{} = signer, opts) when is_binary(message) do
    sign(parse_message(message), signer, opts)
  end

  def sign(message_hash, %Definition{} = signer, opts) when is_integer(message_hash) do
    rounds = Keyword.get(opts, :rounds, @default_rounds)
    %{braid_size: n, word_length: wl} = signer.generator

    commits_with_r =
      for _ <- 1..rounds do
        r = Braid.random_word(n, wl)
        {BraidSet.conjugate(r, signer.public), r}
      end

    bits = challenge_bits(message_hash, Enum.map(commits_with_r, &elem(&1, 0)), rounds)

    responses =
      Enum.zip(commits_with_r, bits)
      |> Enum.map(fn
        {{_c, r}, 0} -> {0, r}
        {{_c, r}, 1} -> {1, Braid.compose(r, signer.private)}
      end)

    {:braid_sig, rounds, responses}
  end

  def verify(message, signature, %Definition{} = signer) when is_binary(message) do
    verify(parse_message(message), signature, signer)
  end

  def verify(message_hash, {:braid_sig, rounds, responses}, %Definition{} = signer)
      when is_integer(message_hash) do
    %{base: base} = signer.generator

    rebuilt =
      Enum.map(responses, fn
        {0, r} -> BraidSet.conjugate(r, signer.public)
        {1, z} -> BraidSet.conjugate(z, base)
      end)

    expected = challenge_bits(message_hash, rebuilt, rounds)
    given = Enum.map(responses, fn {b, _} -> b end)

    length(responses) == rounds and expected == given
  end

  # Fiat–Shamir challenge: hash the message together with the *permutations* of the
  # round commitments. Hashing the permutation (not the braid word) is what lets the
  # signer and verifier — who rebuild each commitment from the response — agree on
  # byte-identical input, since braid words have no canonical form.
  defp challenge_bits(message_hash, commitments, rounds) do
    commit_bytes =
      commitments |> Enum.map(&Braid.permutation/1) |> :erlang.term_to_binary()

    digest = :crypto.hash(:sha256, <<message_hash::integer-64, commit_bytes::binary>>)
    bits = for <<bit::1 <- digest>>, do: bit
    Enum.take(bits, rounds)
  end

  defp parse_message(binary) when is_binary(binary) do
    <<m::integer-64, _::binary>> = pad64(binary)
    m
  end

  defp pad64(b) when byte_size(b) >= 8, do: b
  defp pad64(b), do: <<b::binary, 0::size((8 - byte_size(b)) * 8)>>
end
