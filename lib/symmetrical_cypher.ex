defmodule SymmetricalCypher do
  def swap_blocks(bits, pos, block_size \\ 1)

  def swap_blocks(bits, pos, block_size) when is_bitstring(bits) do
    prefix = pos * block_size
    <<pre::size(^prefix), s1::size(^block_size), s2::size(^block_size), post::bitstring>> = bits

    <<pre::size(prefix), s2::size(block_size), s1::size(block_size), post::bitstring>>
  end

  def swap_bits(bits, pos), do: swap_blocks(bits, pos)

  def apply_braid_cypher(bits, braid, opts \\ []) do
    block_size = Keyword.get(opts, :block_size, 1)

    for letter <- Braid.as_list(braid), reduce: bits do
      acc -> swap_blocks(acc, letter, block_size)
    end
  end
end
