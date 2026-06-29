defmodule Encryption do
  alias GroupDefinitions.PrimeFiniteSet, as: UsedGroup

  @spec encrypt(binary() | number(), struct(), number(), number()) ::
          {number(), number()}
  def encrypt(
        binary_message,
        %UsedGroup{generator: %{prime: prime}} = key,
        target_public,
        exponent
      )
      when is_binary(binary_message) do
    message = parse_message(binary_message, prime)
    encrypt(message, key, target_public, exponent)
  end

  def encrypt(
        message,
        %UsedGroup{generator: %{generator: generator, prime: prime}},
        target_public,
        exponent
      )
      when is_number(message) do
    c1 = UsedGroup.apply_operation(generator, exponent, prime: prime)
    c2 = message * Utils.pow_mod(target_public, exponent, prime)
    {c1, c2}
  end

  @spec decrypt({number(), number()}, struct()) :: number()
  def decrypt({c1, c2}, %UsedGroup{private: private, generator: %{prime: prime}}) do
    shared_inverse = UsedGroup.apply_inverse(c1, private, prime: prime)

    (c2 * shared_inverse) |> rem(prime)
  end

  def sign(message_hash, %UsedGroup{generator: %{prime: prime}} = key)
      when is_binary(message_hash) do
    message = parse_message(message_hash, prime)
    sign(message, key)
  end

  def sign(message, %UsedGroup{generator: %{generator: generator, prime: prime}, private: private})
      when is_number(message) do
    exponent = (prime - 1) |> :rand.uniform() |> PrimeGenerator.gen_prime()
    exponent_inverse = Utils.general_modular_inverse(exponent, prime - 1)

    r = UsedGroup.apply_operation(generator, exponent, prime: prime)
    s = (exponent_inverse * (message - private * r)) |> Integer.mod(prime - 1)
    {r, s}
  end

  def verify(message_hash, signed, prime, generator, public_key) when is_binary(message_hash) do
    message = parse_message(message_hash, prime)
    verify(message, signed, prime, generator, public_key)
  end

  def verify(message, {r, s}, prime, generator, public_key) when is_number(message) do
    message_check = Utils.pow_mod(generator, message, prime)

    key_pow = Utils.pow_mod(public_key, r, prime)
    r_pow = Utils.pow_mod(r, s, prime)

    message_check == rem(key_pow * r_pow, prime)
  end

  defp parse_message(message_binary, prime) when bit_size(message_binary) == prime do
    <<message::size(^prime)>> = message_binary
    message
  end

  defp parse_message(message_binary, prime) when bit_size(message_binary) > prime do
    <<message::size(^prime), _::bitstring>> = message_binary
    message
  end

  defp parse_message(message_binary, prime) when bit_size(message_binary) < prime do
    size = bit_size(message_binary)
    <<message::size(^size)>> = message_binary
    message
  end
end
