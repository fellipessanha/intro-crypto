defmodule PrimeGenerator do
  # Deterministic witnesses for all n < 3.3×10^24 (covers 2^64)
  @witnesses [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]

  @doc "Largest prime <= n, or nil if none."
  def gen_prime(n) when n < 2, do: nil

  def gen_prime(n) do
    n |> Stream.iterate(&(&1 - 1)) |> Enum.find(&prime?/1)
  end

  def prime?(n) when n < 2, do: false
  # 2, 3
  def prime?(n) when n < 4, do: true
  def prime?(n) when rem(n, 2) == 0, do: false

  def prime?(n) do
    {d, r} = factor_twos(n - 1, 0)
    Enum.all?(@witnesses, fn a -> a >= n or witness_ok?(a, d, r, n) end)
  end

  defp factor_twos(d, r) when rem(d, 2) == 0, do: factor_twos(div(d, 2), r + 1)
  defp factor_twos(d, r), do: {d, r}

  defp witness_ok?(a, d, r, n) do
    x = pow_mod(a, d, n)

    if x == 1 or x == n - 1 do
      true
    else
      Enum.reduce_while(1..(r - 1)//1, x, fn _, x ->
        x = rem(x * x, n)
        if x == n - 1, do: {:halt, :ok}, else: {:cont, x}
      end) == :ok
    end
  end

  @doc "Fast modular exponentiation: base^exp rem mod, without building base^exp."
  def pow_mod(base, exp, mod), do: do_pow_mod(rem(base, mod), exp, mod, 1)
  defp do_pow_mod(_b, 0, _m, acc), do: acc

  defp do_pow_mod(b, exp, m, acc) do
    acc = if rem(exp, 2) == 1, do: rem(acc * b, m), else: acc
    do_pow_mod(rem(b * b, m), div(exp, 2), m, acc)
  end
end
