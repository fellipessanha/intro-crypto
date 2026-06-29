defmodule BraidSetTest do
  use ExUnit.Case
  alias GroupDefinitions.{BraidSet, Definition}

  test "check BraidSet.new returns valid definitions" do
    %Definition{} = BraidSet.new()
  end

  test "check BraidSet.new accepts the keyword arguments as expected" do
    private_key_length = 20
    word_length = 10
    braid_size = 90

    %Definition{private: {detailed, reduced}} =
      BraidSet.new(
        private_key_length: private_key_length,
        word_length: word_length,
        braid_size: braid_size
      )

    assert length(detailed) == 20
    assert %Braid{braid_size: ^braid_size} = reduced
  end

  test "check BraidSet.new generates a canocical reduced braid" do
    %Definition{private: {_, reduced}} = BraidSet.new()

    pairs = Braid.as_list(reduced) |> Enum.chunk_every(2, 1, :discard)
    assert Enum.all?(pairs, fn [left, right] -> not Braid.inverse_letter?(left, right) end)
  end
end
