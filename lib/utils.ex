defmodule Utils do
  @doc "Fast modular exponentiation: base^exp rem mod, without building base^exp."
  def pow_mod(base, exp, mod), do: do_pow_mod(rem(base, mod), exp, mod, 1)
  defp do_pow_mod(_b, 0, _m, acc), do: acc

  defp do_pow_mod(b, exp, m, acc) do
    acc = if rem(exp, 2) == 1, do: rem(acc * b, m), else: acc
    do_pow_mod(rem(b * b, m), div(exp, 2), m, acc)
  end

  def modular_inverse(value, modulus), do: pow_mod(value, modulus - 2, modulus)
end
