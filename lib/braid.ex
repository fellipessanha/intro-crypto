defmodule Braid do
  @moduledoc """
  Braid words as packed binaries. Each letter occupies `bits` bits:
      sigma_i     -> 2*(i-1)
      sigma_i^-1  -> 2*(i-1) + 1
  LSB of each letter is the sign bit; XOR with 1 inverts.
  """

  import Bitwise

  defstruct [:bits, :braid_size, :data]
  @type t :: %__MODULE__{bits: pos_integer(), braid_size: pos_integer, data: bitstring()}

  @spec bits_for(pos_integer()) :: pos_integer()
  def bits_for(n) when n >= 2 do
    :math.log2(2 * (n - 1)) |> :math.ceil() |> trunc()
  end

  def bits_for(_), do: 1

  def as_list(%__MODULE__{bits: bits, data: data}) do
    for <<letter::size(^bits) <- data>>, do: letter
  end

  @doc """
  Underlying permutation of the braid in the symmetric group S_n.

  Each letter `sigma_i` (and its inverse) maps to the transposition that swaps
  strands `i` and `i+1`. The result is the product of those transpositions read
  left to right, returned as a 0-based list of length `braid_size`.

  This is a homomorphism `B_n -> S_n`, so it is a canonical invariant: equal
  braids (even with different letter sequences) share the same permutation, and
  free reduction does not change it (a `sigma sigma^-1` pair contributes the
  identity).
  """
  @spec permutation(t()) :: [non_neg_integer()]
  def permutation(%__MODULE__{braid_size: n} = braid) do
    identity = Enum.to_list(0..(n - 1))

    for letter <- as_list(braid), reduce: identity do
      perm ->
        lo = div(letter, 2)
        swap(perm, lo, lo + 1)
    end
  end

  defp swap(list, i, j) do
    vi = Enum.at(list, i)
    vj = Enum.at(list, j)

    list
    |> List.replace_at(i, vj)
    |> List.replace_at(j, vi)
  end

  @spec new(pos_integer(), list()) :: t()
  def new(n, data) do
    braid_bitsize = bits_for(n)

    if Enum.map(data, fn i -> i < n end) |> Enum.all?() do
      bitstring_data = for letter <- data, into: <<>>, do: <<letter::size(braid_bitsize)>>
      {:ok, %__MODULE__{braid_size: n, bits: braid_bitsize, data: bitstring_data}}
    else
      {:error, "input braid does not match input braid size"}
    end
  end

  def random_letter(n) do
    value = :rand.uniform(n) - 1
    <<value::size(bits_for(n))>>
  end

  def random_word(n, word_size) do
    n_bits = bits_for(n)

    data =
      for _ <- 1..word_size, reduce: <<>> do
        <<>> ->
          value = :rand.uniform(n) - 1
          <<value::size(n_bits)>>

        acc ->
          last =
            case acc do
              <<last::size(^n_bits)>> -> last
              <<last::size(^n_bits), _::bitstring>> -> last
            end

          value =
            case :rand.uniform(n) - 2 do
              x when bxor(x, 1) == last -> n - 1
              x -> x
            end

          <<value::size(n_bits), acc::bitstring>>
      end

    %__MODULE__{braid_size: n, bits: n_bits, data: data}
  end

  @doc "Free reduction: cancel adjacent inverse pairs."
  @spec free_reduce(t()) :: t()
  def free_reduce(%__MODULE__{bits: bits, braid_size: braid_size, data: data}) do
    letters = for <<l::size(^bits) <- data>>, do: l
    reduced = do_reduce(letters, [])

    out =
      for l <- reduced, reduce: <<>> do
        acc -> <<acc::bitstring, l::size(bits)>>
      end

    %__MODULE__{bits: bits, braid_size: braid_size, data: out}
  end

  defguard is_inverse_letter(left, right) when bxor(left, right) == 1
  def inverse_letter?(left, right) when is_inverse_letter(left, right), do: true
  def inverse_letter?(_, _), do: false

  defp do_reduce([], acc), do: Enum.reverse(acc)

  defp do_reduce([l | rest], [top | stack]) when is_inverse_letter(l, top),
    do: do_reduce(rest, stack)

  defp do_reduce([l | rest], stack),
    do: do_reduce(rest, [l | stack])

  @spec compose(t(), t()) :: t()
  def compose(
        %__MODULE__{braid_size: l_size, bits: l_bits} = left,
        %__MODULE__{braid_size: r_size} = right
      )
      when l_size == r_size do
    list_l = as_list(left)
    list_r = as_list(right)
    data = compose(list_l, list_r)

    bitstring_data =
      for letter <- data, into: <<>> do
        <<letter::size(l_bits)>>
      end

    %__MODULE__{braid_size: l_size, bits: l_bits, data: bitstring_data}
  end

  def compose(%__MODULE__{}, %__MODULE__{}),
    do: raise("Unable to operate between Braids of different bit_sizes")

  def compose(left, right) when is_list(left) and is_list(right) do
    {left_reversed, right} = left |> Enum.reverse() |> remove_leading_inverses(right)
    Enum.reverse(left_reversed) ++ right
  end

  defp remove_leading_inverses([l_head | l_tail], [r_head | r_tail])
       when is_inverse_letter(l_head, r_head),
       do: remove_leading_inverses(l_tail, r_tail)

  defp remove_leading_inverses(left, right), do: {left, right}

  @spec invert_letter(bitstring() | number(), number() | none()) :: bitstring()
  def invert_letter(letter_data, letter_size \\ nil)
  def invert_letter(letter_data, nil), do: invert_letter(letter_data, bit_size(letter_data))

  def invert_letter(letter_data, letter_size) when is_bitstring(letter_data) do
    <<letter_repr::size(^letter_size)>> = letter_data
    invert_letter(letter_repr, letter_size)
  end

  def invert_letter(letter_repr, letter_size) when is_number(letter_repr) do
    <<bxor(letter_repr, 1)::size(letter_size)>>
  end

  def invert(%__MODULE__{bits: bits, braid_size: braid_size, data: data}) do
    inverted_letter_data =
      for <<letter::size(^bits) <- data>>, reduce: <<>> do
        acc -> <<invert_letter(letter, bits)::bitstring, acc::bitstring>>
      end

    %__MODULE__{bits: bits, braid_size: braid_size, data: inverted_letter_data}
  end
end
