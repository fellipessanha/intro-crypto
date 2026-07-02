defmodule Bench.Params do
  @moduledoc """
  Parameter sweeps and per-trial randomizers.

  Prime bit-size is capped at 63: `PrimeGenerator` uses a fixed Miller-Rabin
  witness set that is only deterministic below ~2^64, so we keep a 1-bit margin.
  """

  # ── Sweeps ────────────────────────────────────────────────────────────────
  def prime_bit_sweep, do: [16, 24, 32, 40, 48, 56, 63]

  def braid_size_sweep, do: [10, 20, 40, 80, 120, 160]

  def word_length_sweep, do: [20, 50, 100, 200]

  def base_word_length, do: 20

  def sign_rounds_sweep, do: [8, 32]

  # Sweep used for the cryptanalysis component (one axis per backend).
  def break_braid_sweep, do: [10, 20, 40, 80, 120, 160]

  # ── Per-trial randomizers ──────────────────────────────────────────────────

  @doc """
  A random prime whose bit-length is exactly `bits` (top bit set). `gen_prime`
  searches downward, so we draw from the upper half of the bucket to keep the
  result in-bucket with high probability.
  """
  def random_prime(bits) do
    lo = Bitwise.bsl(1, bits - 1)
    hi = Bitwise.bsl(1, bits) - 1
    n = lo + :rand.uniform(hi - lo + 1) - 1
    PrimeGenerator.gen_prime(n)
  end

  @doc "A random 128-bit message as an integer (braid encryption requires 128 bits)."
  def random_message_128, do: :rand.uniform(Bitwise.bsl(1, 128)) - 1

  @doc "A random message that fits inside a `bits`-bit prime field."
  def random_message_below(prime), do: :rand.uniform(prime - 1)

  @doc "Seed the PRNG deterministically so a run is reproducible from `--seed`."
  def seed(s) when is_integer(s) do
    :rand.seed(:exsss, {s, s * 7 + 1, s * 13 + 3})
    s
  end
end
