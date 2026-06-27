defmodule Encryption do
  @spec encrypt(binary() | number(), struct(), number(), number()) ::
          {number(), number()}
  def encrypt(binary_message, %KeyHandler{prime: prime} = key, target_public, exponent)
      when is_binary(binary_message) do
    <<message::size(^prime)>> = binary_message
    encrypt(message, key, target_public, exponent)
  end

  def encrypt(message, %KeyHandler{generator: generator, prime: prime}, target_public, exponent)
      when is_number(message) do
    c1 = Utils.pow_mod(generator, exponent, prime)
    c2 = message * Utils.pow_mod(target_public, exponent, prime)
    {c1, c2}
  end

  @spec decrypt({number(), number()}, struct()) :: number()
  def decrypt({c1, c2}, %KeyHandler{private: private, prime: prime}) do
    shared_secret = Utils.pow_mod(c1, private, prime)
    shared_inverse = Utils.modular_inverse(shared_secret, prime)

    (c2 * shared_inverse) |> rem(prime)
  end
end
