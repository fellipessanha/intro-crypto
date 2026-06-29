defmodule GroupDefinitions.BraidSet do
  @moduledoc """
  Ko–Lee style braid Diffie–Hellman over the braid group `B_n`.

  Two parties share a public base braid `x`. Each party holds a secret braid `s`
  drawn from one of two *commuting* subgroups and publishes `public = s·x·s⁻¹`.
  Because the two subgroups touch disjoint strands their secrets commute, so both
  parties recover the same shared element by conjugating the peer's public key
  with their own secret.

  See `BraidEncryption` for how the shared element is turned into key material.
  """
  @behaviour GroupDefinitions.Definition

  alias GroupDefinitions.Definition

  @default_braid_size 80
  @default_word_length 50
  @default_base_word_length 20

  @doc """
  Builds a party's key material.

  `new/0` (or with a keyword list) builds the first party from the "left"
  subgroup and freshly generates the shared public parameters (the base braid
  `x` and the partition point `mid`). `new/1` given a peer `Definition` builds the
  second party from the "right" subgroup, reusing those public parameters.
  """
  @impl true
  def new(opts \\ [])

  def new(%Definition{generator: generator}) do
    build(generator, right_range(generator))
  end

  def new(opts) when is_list(opts) do
    braid_size = Keyword.get(opts, :braid_size, @default_braid_size)
    word_length = Keyword.get(opts, :word_length, @default_word_length)
    base_word_length = Keyword.get(opts, :base_word_length, @default_base_word_length)

    mid = div(braid_size, 2)
    base = Braid.random_word(braid_size, base_word_length)

    generator = %{base: base, mid: mid, braid_size: braid_size, word_length: word_length}
    build(generator, left_range(generator))
  end

  defp build(%{base: base} = generator, range) do
    secret = random_subgroup_word(generator, range)

    %Definition{
      generator: generator,
      private: secret,
      public: conjugate(secret, base)
    }
  end

  @impl true
  def apply_operation(left, right, _ \\ [])

  def apply_operation(left, right, _) do
    Braid.compose(left, right)
  end

  @impl true
  def apply_inverse(_left, _right, _ \\ []) do
  end

  @doc """
  Shared element: the peer's public key conjugated by our own secret.

  Both parties arrive at the same group element because their secrets commute.
  """
  def get_shared_secret(my_secret, peer_public) do
    conjugate(my_secret, peer_public) |> Braid.free_reduce()
  end

  # Conjugation `s·b·s⁻¹`.
  defp conjugate(secret, braid) do
    secret
    |> Braid.compose(braid)
    |> Braid.compose(Braid.invert(secret))
  end

  # Strands `1..(mid-1)` (left) and `(mid+1)..(n-1)` (right) leave a gap at `mid`,
  # so every left generator commutes with every right generator.
  defp left_range(%{mid: mid}), do: 1..(mid - 1)
  defp right_range(%{mid: mid, braid_size: n}), do: (mid + 1)..(n - 1)

  # A random word using only generators `sigma_i` for `i` in `range`.
  defp random_subgroup_word(%{braid_size: braid_size, word_length: word_length}, range) do
    bits = Braid.bits_for(braid_size)

    data =
      for _ <- 1..word_length, into: <<>> do
        i = Enum.random(range)
        sign = Enum.random(0..1)
        <<2 * (i - 1) + sign::size(bits)>>
      end

    %Braid{braid_size: braid_size, bits: bits, data: data} |> Braid.free_reduce()
  end
end
