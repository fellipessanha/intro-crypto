defmodule GroupDefinitions.BraidSet do
  @behaviour GroupDefinitions.Definition

  @default_braid_size 80
  @default_generator_size 20
  @default_word_length 5
  @default_private_key_word_length 50

  @impl true
  def new(opts \\ [])

  def new(opts) do
    braid_size = Keyword.get(opts, :size, @default_braid_size)
    generator_count = Keyword.get(opts, :generator_count, @default_generator_size)
    word_count = Keyword.get(opts, :word_count, @default_word_length)
    private_key_length = Keyword.get(opts, :private_key_length, @default_private_key_word_length)

    new(braid_size, generator_count, word_count, private_key_length)
  end

  defp new(braid_size, generator_count, word_count, private_key_length) do
  end

  @impl true
  def apply_operation(left, right, _ \\ [])

  def apply_operation(left, right, _) do
    {reverse_left, right} = left |> Enum.reverse() |> remove_inverses(right)
    Enum.reverse(reverse_left) ++ right
  end

  @impl true
  def apply_inverse(left, right, _ \\ []), do: nil

  defp remove_inverses([l_head | l_tail], [r_head | r_tail]) when l_head == r_head,
    do: remove_inverses(l_tail, r_tail)

  defp remove_inverses(left, right), do: {left, right}
end
