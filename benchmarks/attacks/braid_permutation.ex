defmodule Bench.Attacks.BraidPermutation do
  @moduledoc """
  Breaking the naive braid encryption by exploiting the documented `B_n -> S_n`
  collapse (see `BraidEncryption`'s moduledoc).

  `BraidEncryption.key_material/2`, `sign/3` and `verify/3` all reduce the braid
  to its *permutation* `Braid.permutation/1` before hashing. The hard problem the
  Ko–Lee exchange leans on (conjugacy search in `B_n`) therefore degrades to
  conjugacy in `S_n`, which is solved in polynomial time by matching cycle types.

  An attacker who recovers any permutation `ρ` with `ρ·π(base)·ρ⁻¹ = π(public)`
  can build a braid realizing `ρ` and impersonate the secret holder:

    * `forge/3` produces a signature that `BraidEncryption.verify/3` accepts,
      without ever knowing the real secret braid (deterministic, polynomial).
    * `break_encryption/4` reconstructs the XOR key material and recovers the
      plaintext (subject to the `S_n` centralizer ambiguity — see below).

  Everything here uses only public values (`base`, the two public keys, the
  ciphertext) plus, for measurement, a known-plaintext oracle.
  """

  alias GroupDefinitions.{BraidSet, Definition}

  # ── Permutation helpers (a permutation is the list returned by Braid.permutation/1) ──

  @doc "Cycle decomposition of a permutation list (function form: f(i) = Enum.at(p, i))."
  def cycles(perm) do
    n = length(perm)
    arr = List.to_tuple(perm)

    {cycles, _seen} =
      Enum.reduce(0..(n - 1), {[], MapSet.new()}, fn i, {cycles, seen} ->
        if MapSet.member?(seen, i) do
          {cycles, seen}
        else
          cycle = build_cycle(arr, i)
          {[cycle | cycles], Enum.reduce(cycle, seen, &MapSet.put(&2, &1))}
        end
      end)

    Enum.reverse(cycles)
  end

  defp build_cycle(arr, start), do: build_cycle(arr, start, start, [])
  defp build_cycle(arr, start, cur, acc) do
    nxt = elem(arr, cur)
    if nxt == start, do: Enum.reverse([cur | acc]), else: build_cycle(arr, start, nxt, [cur | acc])
  end

  @doc "Inverse permutation."
  def invert_perm(perm) do
    n = length(perm)
    inv = :array.new(n)

    inv =
      perm
      |> Enum.with_index()
      |> Enum.reduce(inv, fn {v, i}, acc -> :array.set(v, i, acc) end)

    :array.to_list(inv)
  end

  @doc """
  A permutation `ρ` (as a list) conjugating `base_perm` to `target_perm` by cycle
  matching, or `nil` if cycle types differ. Convention may be the opposite of the
  braid homomorphism's; callers verify at the braid level and fall back to `ρ⁻¹`.
  """
  def conjugator(base_perm, target_perm) do
    bc = cycles(base_perm) |> Enum.group_by(&length/1)
    tc = cycles(target_perm) |> Enum.group_by(&length/1)

    if Map.keys(bc) |> Enum.sort() == Map.keys(tc) |> Enum.sort() and
         Enum.all?(bc, fn {len, cs} -> length(cs) == length(Map.get(tc, len, [])) end) do
      n = length(base_perm)

      mapping =
        Enum.reduce(bc, %{}, fn {len, base_cycles}, acc ->
          target_cycles = Map.fetch!(tc, len)

          base_cycles
          |> Enum.zip(target_cycles)
          |> Enum.reduce(acc, fn {bcyc, tcyc}, acc ->
            bcyc |> Enum.zip(tcyc) |> Enum.reduce(acc, fn {b, t}, acc -> Map.put(acc, b, t) end)
          end)
        end)

      for i <- 0..(n - 1), do: Map.fetch!(mapping, i)
    else
      nil
    end
  end

  # ── Braid construction from a permutation ───────────────────────────────────

  @doc """
  A braid whose `Braid.permutation/1` equals `perm`, built from adjacent
  transpositions (bubble each target value into place). Letters use the full
  generator alphabet, so we build the struct directly rather than via `Braid.new/2`.
  """
  def perm_to_braid(perm) do
    n = length(perm)
    bits = Braid.bits_for(n)
    letters = decompose(perm)
    data = for l <- letters, into: <<>>, do: <<l::size(bits)>>
    %Braid{braid_size: n, bits: bits, data: data}
  end

  # Adjacent-transposition decomposition: for each position i, find target[i] in
  # the working array and bubble it left to i, emitting one letter per swap.
  defp decompose(target) do
    n = length(target)
    arr = List.to_tuple(Enum.to_list(0..(n - 1)))

    {letters, _arr} =
      Enum.reduce(0..(n - 1), {[], arr}, fn i, {letters, arr} ->
        want = Enum.at(target, i)
        j = find_from(arr, i, want)
        bubble_left(arr, j, i, letters)
      end)

    # `bubble_left` prepends each swap, so `letters` is in reverse application
    # order; `Braid.permutation/1` reads letters left-to-right, so flip it back.
    Enum.reverse(letters)
  end

  defp find_from(arr, i, want) do
    if elem(arr, i) == want, do: i, else: find_from(arr, i + 1, want)
  end

  # Swap positions (m-1, m) for m = j down to i+1. The letter for that swap has
  # lo = m-1, i.e. value 2*(m-1).
  defp bubble_left(arr, j, i, letters) when j <= i, do: {letters, arr}

  defp bubble_left(arr, j, i, letters) do
    a = elem(arr, j - 1)
    b = elem(arr, j)
    arr = arr |> put(j - 1, b) |> put(j, a)
    bubble_left(arr, j - 1, i, [2 * (j - 1) | letters])
  end

  defp put(tuple, idx, val), do: :erlang.setelement(idx + 1, tuple, val)

  # ── Conjugator recovery, verified at the braid level ────────────────────────

  @doc """
  Recover a braid `s'` with `π(s'·base·s'⁻¹) = π(public)`, i.e. a fake secret whose
  permutation impersonates the real one. Tries the cycle-matched conjugator and
  its inverse, picking whichever verifies. Returns `{:ok, s'}` or `:no_conjugator`.
  """
  def recover_secret(base, public) do
    base_perm = Braid.permutation(base)
    target_perm = Braid.permutation(public)

    case conjugator(base_perm, target_perm) do
      nil ->
        :no_conjugator

      rho ->
        candidates = [rho, invert_perm(rho)]

        Enum.find_value(candidates, :no_conjugator, fn p ->
          s = perm_to_braid(p)

          if Braid.permutation(BraidSet.conjugate(s, base)) == target_perm,
            do: {:ok, s},
            else: false
        end)
    end
  end

  # ── Signature forgery ───────────────────────────────────────────────────────

  @doc """
  Forge a signature for `message` against `signer` (using only `signer.public` and
  `signer.generator.base`). Returns `{accepted?, signature}`.
  """
  def forge(message, %Definition{} = signer, opts \\ []) do
    %{base: base} = signer.generator

    case recover_secret(base, signer.public) do
      {:ok, fake_secret} ->
        fake_signer = %Definition{
          generator: signer.generator,
          public: signer.public,
          private: fake_secret
        }

        sig = BraidEncryption.sign(message, fake_signer, opts)
        {BraidEncryption.verify(message, sig, signer), sig}

      :no_conjugator ->
        {false, nil}
    end
  end

  # ── Encryption key recovery ─────────────────────────────────────────────────

  @doc """
  Attempt to recover the plaintext of `{c1, c2}` (where `c1` is the sender's
  public key) given the recipient's public key and the shared `base`, using a
  known-plaintext oracle. Tries both the recipient-side and sender-side
  conjugators (the `S_n` centralizer can make a single one disagree with the real
  shared permutation). Returns `{recovered?, plaintext_or_nil}`.
  """
  def break_encryption({c1, c2} = _ciphertext, recipient_public, base, known_plaintext, opts \\ []) do
    candidates =
      [
        # Recipient view: s_r · c1 · s_r⁻¹  (recover s_r from base -> recipient_public)
        shared_candidate(base, recipient_public, c1),
        # Sender view: s_s · recipient_public · s_s⁻¹  (recover s_s from base -> c1)
        shared_candidate(base, c1, recipient_public)
      ]
      |> Enum.reject(&is_nil/1)

    Enum.find_value(candidates, {false, nil}, fn shared ->
      pt = Bitwise.bxor(c2, key_material(shared, opts))
      if pt == known_plaintext, do: {true, pt}, else: false
    end)
  end

  # Recover a fake secret from `base -> public_to_match`, then conjugate `other`
  # by it to reproduce a candidate shared element. nil if no conjugator.
  defp shared_candidate(base, public_to_match, other) do
    case recover_secret(base, public_to_match) do
      {:ok, secret} -> BraidSet.conjugate(secret, other) |> Braid.free_reduce()
      :no_conjugator -> nil
    end
  end

  # Mirror of BraidEncryption's private key_material/2.
  defp key_material(shared, opts) do
    hash_option = Keyword.get(opts, :hash_option, :md5)

    shared
    |> Braid.permutation()
    |> :erlang.term_to_binary()
    |> then(&:crypto.hash(hash_option, &1))
    |> :binary.decode_unsigned()
  end
end
