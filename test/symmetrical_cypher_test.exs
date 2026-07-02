defmodule SymmetricalCypherTest do
  use ExUnit.Case

  describe "swap_bits/2" do
    test "swaps the bit at the 0-indexed position with its neighbour" do
      # bit 0 is set, bit 1 is clear -> after swap bit 1 is set, bit 0 clear
      assert SymmetricalCypher.swap_bits(<<0b10000000>>, 0) == <<0b01000000>>
    end

    test "applying the same swap twice restores the original" do
      bits = <<0b10110101>>
      once = SymmetricalCypher.swap_bits(bits, 6)
      assert SymmetricalCypher.swap_bits(once, 6) == bits
    end

    test "leaves bits outside the swapped positions untouched" do
      # only bits 4 (set) and 5 (clear) move; the rest stay put
      assert SymmetricalCypher.swap_bits(<<0b01001010>>, 4) == <<0b01000110>>
    end
  end

  describe "apply_braid_cypher/2" do
    test "the empty braid is the identity" do
      {:ok, braid} = Braid.new(8, [])
      msg = <<0b10110101>>
      assert SymmetricalCypher.apply_braid_cypher(msg, braid) == msg
    end

    test "applies each letter as a transposition of adjacent bits" do
      {:ok, braid} = Braid.new(8, [1, 3])
      # 0-indexed: letter 1 swaps bits 1<->2, letter 3 swaps bits 3<->4
      assert SymmetricalCypher.apply_braid_cypher(<<0b01010000>>, braid) == <<0b00101000>>
    end

    test "a single-letter braid is its own inverse" do
      {:ok, braid} = Braid.new(8, [4])
      msg = <<0b10110101>>

      round_trip =
        msg
        |> SymmetricalCypher.apply_braid_cypher(braid)
        |> SymmetricalCypher.apply_braid_cypher(braid)

      assert round_trip == msg
    end

    test "applying the reversed letter order inverts the cypher" do
      letters = [1, 2, 3, 1, 5]
      {:ok, braid} = Braid.new(8, letters)
      {:ok, reversed} = Braid.new(8, Enum.reverse(letters))
      msg = <<0b10110101>>

      encrypted = SymmetricalCypher.apply_braid_cypher(msg, braid)
      decrypted = SymmetricalCypher.apply_braid_cypher(encrypted, reversed)

      assert encrypted != msg
      assert decrypted == msg
    end
  end

  test "swap byte blocks" do
    letters = [1, 2]
    {:ok, braid} = Braid.new(8, letters)
    {:ok, reversed} = Braid.new(8, Enum.reverse(letters))
    msg = "test message"

    encrypted = SymmetricalCypher.apply_braid_cypher(msg, braid, block_size: 8)
    decrypted = SymmetricalCypher.apply_braid_cypher(encrypted, reversed, block_size: 8)

    # 0-indexed: letter 1 swaps bytes 1<->2, letter 2 swaps bytes 2<->3: "test" -> "tste"
    assert encrypted == "tste message"
    assert decrypted == msg
  end
end
