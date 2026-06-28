defmodule BraidTest do
  use ExUnit.Case

  test "test new() returns correct data on valid input" do
    assert {:ok, %Braid{}} = Braid.new(8, [1, 7, 6])
  end

  test "test new() returns error on invalid inputs" do
    assert {:error, error} = Braid.new(5, [1, 2, 10])
    assert String.contains?(error, "not match")
  end

  test "check if free_reduce cascades inverse removals" do
    assert {:ok, braid} = Braid.new(8, [1, 2, 4, 5, 3, 0, 1])

    reduced = Braid.free_reduce(braid)

    assert reduced.data == <<1::size(braid.bits)>>
  end

  test "composing words with different bitsizes fails" do
    {:ok, braid1} = Braid.new(8, [1, 3, 5])
    {:ok, braid2} = Braid.new(7, [1, 3, 5])

    assert_raise RuntimeError, "Unable to operate between Braids of different bit_sizes", fn ->
      Braid.compose(braid1, braid2)
    end
  end

  test "composing words without inverses preserves all letters" do
    {:ok, braid1} = Braid.new(8, [1, 3, 5])
    {:ok, braid2} = Braid.new(8, [1, 3, 5])

    %Braid{bits: compose_bits, data: data} = Braid.compose(braid1, braid2)

    assert compose_bits == braid1.bits
    assert data == <<braid1.data::bitstring, braid2.data::bitstring>>
  end

  test "composing also merges inverse letters" do
    {:ok, braid1} = Braid.new(8, [1, 3, 5])
    {:ok, braid2} = Braid.new(8, [4, 2, 5])

    %Braid{bits: compose_bits, data: data} = Braid.compose(braid1, braid2)

    assert compose_bits == braid1.bits
    assert data == <<1::size(compose_bits), 5::size(compose_bits)>>
  end

  test "inverting braids returns expected results" do
    candidates = %{
      %Braid{bits: 8, data: <<1>>} => %Braid{bits: 8, data: <<0>>},
      %Braid{bits: 8, data: <<1, 3, 5>>} => %Braid{bits: 8, data: <<4, 2, 0>>}
    }

    for {input, inverted} <- candidates do
      assert Braid.invert(input) == inverted
    end
  end

  test "random word generates something that makes sense" do
    word_size = 80
    braid_size = 100
    braid = Braid.random_word(braid_size, word_size)

    %Braid{braid_size: ^braid_size, bits: bits, data: data} = braid

    assert bit_size(data) |> rem(braid_size) == bits
    assert Braid.free_reduce(braid) == braid
  end
end
