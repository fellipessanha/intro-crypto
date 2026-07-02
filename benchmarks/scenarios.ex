defmodule Bench.Scenarios do
  @moduledoc """
  `{setup_fun, op_fun}` closures for every (backend × operation) cell.

  `setup_fun/0` builds a fresh randomized context and runs *outside* the timed
  region; `op_fun/1` performs exactly one timed unit of work. This split keeps
  slow key generation (prime search / braid construction) out of per-operation
  timings — except where the cost is intrinsic to the operation (El Gamal `sign`
  generates a nonce prime; that stays inside, and `prime_sign_nonce` attributes it).
  """

  alias GroupDefinitions.{PrimeFiniteSet, BraidSet}
  alias Bench.Params

  # ── Prime finite set ───────────────────────────────────────────────────────

  def prime_keygen(bits) do
    {fn -> bits end,
     fn b -> PrimeFiniteSet.new(prime: Params.random_prime(b)) end}
  end

  def prime_dh(bits) do
    setup = fn ->
      alice = PrimeFiniteSet.new(prime: Params.random_prime(bits))
      bob = PrimeFiniteSet.new(alice)
      {alice, bob}
    end

    op = fn {alice, bob} ->
      PrimeFiniteSet.get_shared_secret(alice.private, bob.public, alice.generator.prime)
    end

    {setup, op}
  end

  def prime_encrypt(bits) do
    setup = fn ->
      prime = Params.random_prime(bits)
      sender = PrimeFiniteSet.new(prime: prime)
      receiver = PrimeFiniteSet.new(sender)
      {Params.random_message_below(prime), sender, receiver.public, :rand.uniform(prime - 1)}
    end

    op = fn {msg, sender, tpub, exp} -> Encryption.encrypt(msg, sender, tpub, exp) end
    {setup, op}
  end

  def prime_decrypt(bits) do
    setup = fn ->
      prime = Params.random_prime(bits)
      sender = PrimeFiniteSet.new(prime: prime)
      receiver = PrimeFiniteSet.new(sender)
      ct = Encryption.encrypt(Params.random_message_below(prime), sender, receiver.public, :rand.uniform(prime - 1))
      {ct, receiver}
    end

    op = fn {ct, receiver} -> Encryption.decrypt(ct, receiver) end
    {setup, op}
  end

  def prime_sign(bits) do
    setup = fn ->
      prime = Params.random_prime(bits)
      key = PrimeFiniteSet.new(prime: prime)
      {Params.random_message_below(prime), key}
    end

    op = fn {msg, key} -> Encryption.sign(msg, key) end
    {setup, op}
  end

  def prime_verify(bits) do
    setup = fn ->
      prime = Params.random_prime(bits)
      key = PrimeFiniteSet.new(prime: prime)
      msg = Params.random_message_below(prime)
      sig = Encryption.sign(msg, key)
      %{generator: %{generator: g, prime: p}, public: pub} = key
      {msg, sig, p, g, pub}
    end

    op = fn {msg, sig, p, g, pub} -> Encryption.verify(msg, sig, p, g, pub) end
    {setup, op}
  end

  # The nonce overhead intrinsic to El Gamal sign: a second prime search plus an
  # extended-GCD inverse mod (p-1). Lets us attribute how much of sign is the nonce.
  def prime_sign_nonce(bits) do
    setup = fn -> Params.random_prime(bits) end

    op = fn prime ->
      exponent = (prime - 1) |> :rand.uniform() |> PrimeGenerator.gen_prime()
      Utils.general_modular_inverse(exponent, prime - 1)
    end

    {setup, op}
  end

  # ── Braid set ──────────────────────────────────────────────────────────────

  defp new_party(n, wl, bwl),
    do: BraidSet.new(braid_size: n, word_length: wl, base_word_length: bwl)

  def braid_keygen(n, wl, bwl) do
    {fn -> {n, wl, bwl} end, fn {n, wl, bwl} -> new_party(n, wl, bwl) end}
  end

  def braid_dh(n, wl, bwl) do
    setup = fn ->
      alice = new_party(n, wl, bwl)
      bob = BraidSet.new(alice)
      {alice, bob}
    end

    op = fn {alice, bob} -> BraidSet.get_shared_secret(alice.private, bob.public) end
    {setup, op}
  end

  def braid_encrypt(n, wl, bwl) do
    setup = fn ->
      sender = new_party(n, wl, bwl)
      receiver = BraidSet.new(sender)
      {Params.random_message_128(), sender, receiver.public}
    end

    op = fn {msg, sender, tpub} -> BraidEncryption.encrypt(msg, sender, tpub) end
    {setup, op}
  end

  def braid_decrypt(n, wl, bwl) do
    setup = fn ->
      sender = new_party(n, wl, bwl)
      receiver = BraidSet.new(sender)
      ct = BraidEncryption.encrypt(Params.random_message_128(), sender, receiver.public)
      {ct, receiver}
    end

    op = fn {ct, receiver} -> BraidEncryption.decrypt(ct, receiver) end
    {setup, op}
  end

  def braid_sign(n, wl, bwl, rounds) do
    setup = fn -> {Params.random_message_128(), new_party(n, wl, bwl)} end
    op = fn {msg, signer} -> BraidEncryption.sign(msg, signer, rounds: rounds) end
    {setup, op}
  end

  def braid_verify(n, wl, bwl, rounds) do
    setup = fn ->
      signer = new_party(n, wl, bwl)
      msg = Params.random_message_128()
      sig = BraidEncryption.sign(msg, signer, rounds: rounds)
      {msg, sig, signer}
    end

    op = fn {msg, sig, signer} -> BraidEncryption.verify(msg, sig, signer) end
    {setup, op}
  end

  @doc """
  Full perf matrix: a list of cells, each `%{backend, operation, param, word_length,
  base_word_length, rounds, scenario: {setup, op}}`. Sign/verify only carry `rounds`.
  """
  def perf_cells do
    bwl = Params.base_word_length()

    prime_cells =
      for bits <- Params.prime_bit_sweep(),
          {op, builder} <- [
            {"keygen", &prime_keygen/1},
            {"dh_shared", &prime_dh/1},
            {"encrypt", &prime_encrypt/1},
            {"decrypt", &prime_decrypt/1},
            {"sign", &prime_sign/1},
            {"verify", &prime_verify/1},
            {"sign_nonce", &prime_sign_nonce/1}
          ] do
        %{
          backend: "prime",
          operation: op,
          param: bits,
          word_length: nil,
          base_word_length: nil,
          rounds: nil,
          scenario: builder.(bits)
        }
      end

    braid_simple_cells =
      for n <- Params.braid_size_sweep(),
          wl <- Params.word_length_sweep(),
          {op, builder} <- [
            {"keygen", &braid_keygen/3},
            {"dh_shared", &braid_dh/3},
            {"encrypt", &braid_encrypt/3},
            {"decrypt", &braid_decrypt/3}
          ] do
        %{
          backend: "braid",
          operation: op,
          param: n,
          word_length: wl,
          base_word_length: bwl,
          rounds: nil,
          scenario: builder.(n, wl, bwl)
        }
      end

    braid_sig_cells =
      for n <- Params.braid_size_sweep(),
          wl <- Params.word_length_sweep(),
          rounds <- Params.sign_rounds_sweep(),
          {op, builder} <- [{"sign", &braid_sign/4}, {"verify", &braid_verify/4}] do
        %{
          backend: "braid",
          operation: op,
          param: n,
          word_length: wl,
          base_word_length: bwl,
          rounds: rounds,
          scenario: builder.(n, wl, bwl, rounds)
        }
      end

    prime_cells ++ braid_simple_cells ++ braid_sig_cells
  end
end
