defmodule Utils do
  @doc "Fast modular exponentiation: base^exp rem mod, without building base^exp."
  def pow_mod(base, exp, mod), do: do_pow_mod(rem(base, mod), exp, mod, 1)
  defp do_pow_mod(_b, 0, _m, acc), do: acc

  defp do_pow_mod(b, exp, m, acc) do
    acc = if rem(exp, 2) == 1, do: rem(acc * b, m), else: acc
    do_pow_mod(rem(b * b, m), div(exp, 2), m, acc)
  end

  @doc """
  Fast modular inverse. modulus **must be a prime number**.
  """
  def modular_inverse(value, modulus), do: pow_mod(value, modulus - 2, modulus)

  @doc """
  General modular inverse. Works for every number but is considerably slower
  """
  def general_modular_inverse(value, modulus) do
    {g, x, _} = extended_gcd(Integer.mod(value, modulus), modulus)

    if g != 1,
      do: raise(ArgumentError, "#{value} has no inverse mod #{modulus}"),
      else: Integer.mod(x, modulus)
  end

  defp extended_gcd(0, b), do: {b, 0, 1}

  defp extended_gcd(a, b) do
    {g, x, y} = extended_gcd(rem(b, a), a)
    {g, y - div(b, a) * x, x}
  end
end
