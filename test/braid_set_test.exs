defmodule BraidSetTest do
  use ExUnit.Case
  alias GroupDefinitions.{BraidSet, Definition}

  # 1-based generator index of a packed letter value.
  defp sigma_index(letter), do: div(letter, 2) + 1

  test "BraidSet.new/0 returns a valid definition" do
    assert %Definition{generator: %{base: %Braid{}}, private: %Braid{}, public: %Braid{}} =
             BraidSet.new()
  end

  test "BraidSet.new/1 reuses the peer's public parameters" do
    alice = BraidSet.new()
    bob = BraidSet.new(alice)

    assert alice.generator == bob.generator
    assert alice.public != bob.public
    assert alice.private != bob.private
  end

  test "the two parties draw secrets from disjoint, commuting subgroups" do
    alice = BraidSet.new()
    bob = BraidSet.new(alice)
    %{mid: mid, braid_size: n} = alice.generator

    alice_indices = Braid.as_list(alice.private) |> Enum.map(&sigma_index/1)
    bob_indices = Braid.as_list(bob.private) |> Enum.map(&sigma_index/1)

    assert Enum.all?(alice_indices, fn i -> i in 1..(mid - 1) end)
    assert Enum.all?(bob_indices, fn i -> i in (mid + 1)..(n - 1) end)
  end

  test "BraidSet.new accepts keyword options" do
    braid_size = 90

    %Definition{generator: %{braid_size: ^braid_size, base: base}} =
      BraidSet.new(braid_size: braid_size, word_length: 10, base_word_length: 5)

    assert %Braid{braid_size: ^braid_size} = base
  end
end
