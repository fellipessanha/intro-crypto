defmodule Braid do
  @moduledoc """
  Braid words as packed binaries. Each letter occupies `bits` bits:
      sigma_i     -> 2*(i-1)
      sigma_i^-1  -> 2*(i-1) + 1
  LSB of each letter is the sign bit; XOR with 1 inverts.
  """

  import Bitwise

  defstruct [:bits, :data]
  @type t :: %__MODULE__{bits: pos_integer(), data: bitstring()}

  @spec bits_for(pos_integer()) :: pos_integer()
  def bits_for(n) when n >= 2 do
    :math.log2(2 * (n - 1)) |> :math.ceil() |> trunc()
  end

  def bits_for(_), do: 1

  defp as_list(%__MODULE__{bits: bits, data: data}) do
    letters = for <<l::size(^bits) <- data>>, do: l
  end

  @spec new(pos_integer(), bitstring()) :: t()
  def new(n, data) do
    braid_bitsize = bits_for(n)
    evaluating = rem(bit_size(data), braid_bitsize)

    if evaluating != 0 do
      {:error, "input braid does not match input braid size"}
    else
      {:ok, %__MODULE__{bits: n, data: data}}
    end
  end

  @doc "Free reduction: cancel adjacent inverse pairs."
  @spec free_reduce(t()) :: t()
  def free_reduce(%__MODULE__{bits: bits, data: data}) do
    letters = for <<l::size(^bits) <- data>>, do: l
    reduced = do_reduce(letters, [])

    out =
      for l <- reduced, reduce: <<>> do
        acc -> <<acc::bitstring, l::size(bits)>>
      end

    %__MODULE__{bits: bits, data: out}
  end

  defguard inverse_letter?(left, right) when bxor(left, right) == 1

  defp do_reduce([], acc), do: Enum.reverse(acc)

  defp do_reduce([l | rest], [top | stack]) when inverse_letter?(l, top),
    do: do_reduce(rest, stack)

  defp do_reduce([l | rest], stack),
    do: do_reduce(rest, [l | stack])

  def compose(%__MODULE__{bits: l_bits} = left, %__MODULE__{bits: r_bits} = right)
      when l_bits == r_bits do
    data = compose(as_list(left), as_list(right)) |> :binary.list_to_bin()
    %__MODULE__{bits: l_bits, data: data}
  end

  def compose(%__MODULE__{bits: l_bits} = left, %__MODULE__{bits: r_bits} = right),
    do: raise("Unable to operate between Braids of different bit_sizes")

  def compose(left, right) when is_list(left) and is_list(right) do
    {left_reversed, right} = left |> Enum.reverse() |> remove_leading_inverses(right)
    Enum.reverse(left_reversed) ++ right
  end

  defp remove_leading_inverses([l_head | l_tail], [r_head | r_tail])
       when inverse_letter?(l_head, r_head),
       do: remove_leading_inverses(l_tail, r_tail)

  defp remove_leading_inverses(left, right), do: {left, right}
end
