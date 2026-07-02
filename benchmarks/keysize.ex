defmodule Bench.KeySize do
  @moduledoc """
  Serialized key/parameter sizes per backend under randomized parameters, plus
  the *effective* keyspace `log2(n!)` for braids — the honest security ceiling,
  since braid security collapses to the `S_n` permutation (see `BraidEncryption`).
  """

  @doc "Number of bits needed to represent a non-negative integer."
  def bit_length(0), do: 1
  def bit_length(n) when n > 0, do: String.length(Integer.to_string(n, 2))

  @doc "log2(n!) = sum_{k=2..n} log2(k)."
  def log2_factorial(n) when n <= 1, do: 0.0

  def log2_factorial(n) do
    Enum.reduce(2..n, 0.0, fn k, acc -> acc + :math.log2(k) end)
  end

  @doc "Sizes for a prime-finite-set key."
  def prime_sizes(%GroupDefinitions.PrimeFiniteSet{} = key) do
    %{generator: %{prime: prime, generator: gen}, public: public} = key
    prime_bits = bit_length(prime)

    %{
      backend: "prime",
      param: prime_bits,
      word_length: nil,
      # Public params a peer needs: prime + generator. Public key: `public`.
      param_bits: prime_bits + bit_length(gen),
      param_bytes: (prime_bits + bit_length(gen)) / 8,
      public_bits: bit_length(public),
      public_bytes: bit_length(public) / 8,
      permutation_bytes: nil,
      # Generic DLP work is ~sqrt(p): effective security ≈ prime_bits / 2.
      effective_security_bits: prime_bits / 2
    }
  end

  @doc "Sizes for a braid key. `public.data` is measured *after* conjugation+reduction."
  def braid_sizes(%GroupDefinitions.Definition{} = key) do
    %{generator: %{base: base, braid_size: n}, public: public} = key
    perm_bytes = byte_size(:erlang.term_to_binary(Braid.permutation(public)))

    %{
      backend: "braid",
      param: n,
      word_length: key.generator.word_length,
      param_bits: bit_size(base.data),
      param_bytes: bit_size(base.data) / 8,
      public_bits: bit_size(public.data),
      public_bytes: bit_size(public.data) / 8,
      permutation_bytes: perm_bytes,
      # Real ceiling: the permutation only takes n! values.
      effective_security_bits: log2_factorial(n)
    }
  end
end
