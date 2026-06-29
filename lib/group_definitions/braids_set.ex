defmodule GroupDefinitions.BraidSet do
  @behaviour GroupDefinitions.Definition

  @default_braid_size 80
  @default_word_count 20
  @default_word_length 5
  @default_private_key_word_length 50

  @impl true
  def new(opts \\ [])

  def new(opts) do
    braid_size = Keyword.get(opts, :braid_size, @default_braid_size)
    word_count = Keyword.get(opts, :word_count, @default_word_count)
    word_length = Keyword.get(opts, :word_length, @default_word_length)
    private_key_length = Keyword.get(opts, :private_key_length, @default_private_key_word_length)

    new(braid_size, word_count, word_length, private_key_length)
  end

  defp new(braid_size, word_count, word_length, private_key_length) do
    generators = for _ <- 1..word_count, do: Braid.random_word(braid_size, word_length)

    private_key =
      for _ <- 1..private_key_length do
        %{generator: Enum.random(generators), inverse: :rand.uniform(2) == 1}
      end

    reduced_private_key =
      for key_detail <- private_key, reduce: nil do
        nil ->
          parse_detailed_key(key_detail)

        acc ->
          value = parse_detailed_key(key_detail)
          Braid.compose(acc, value)
      end

    %GroupDefinitions.Definition{
      generator: generators,
      private: {private_key, reduced_private_key},
      public: nil
    }
  end

  @impl true
  def apply_operation(left, right, _ \\ [])

  def apply_operation(left, right, _) do
    Braid.compose(left, right)
  end

  @impl true
  def apply_inverse(left, right, _ \\ []), do: Braid.compose(left, right) |> Braid.invert()

  defp parse_detailed_key(%{generator: generator, inverse: false}), do: generator
  defp parse_detailed_key(%{generator: generator, inverse: true}), do: Braid.invert(generator)
end
