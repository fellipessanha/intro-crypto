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
    {private_key, reduced_private_key} = generate_private_key(private_key_length, generators)
    public_key = generate_public_key(generators, reduced_private_key)

    %GroupDefinitions.Definition{
      generator: generators,
      private: {private_key, reduced_private_key},
      public: public_key
    }
  end

  @impl true
  def apply_operation(left, right, _ \\ [])

  def apply_operation(left, right, _) do
    Braid.compose(left, right)
  end

  @impl true
  def apply_inverse(left, right, _ \\ []) do
  end

  defp parse_detailed_key(%{generator: generator, inverse: false}), do: generator
  defp parse_detailed_key(%{generator: generator, inverse: true}), do: Braid.invert(generator)

  def generate_public_key(generators, private_key) do
    for generator <- generators do
      Braid.compose(private_key, generator) |> Braid.compose(Braid.invert(private_key))
    end
  end

  def generate_private_key(private_key_length, generators) do
    private_key =
      for _ <- 1..private_key_length do
        {generator, idx} = generators |> Enum.with_index() |> Enum.random()
        %{generator: generator, inverse: Enum.random([true, false]), idx: idx}
      end

    reduced_private_key =
      for key_detail <- private_key, reduce: nil do
        nil ->
          parse_detailed_key(key_detail)

        acc ->
          value = parse_detailed_key(key_detail)
          Braid.compose(acc, value)
      end

    {private_key, reduced_private_key}
  end

  def get_shared_secret({detailed_private_key, reduced_private_key}, public_key) do
    public_part =
      for %{index: idx, inverse: invert} <- detailed_private_key do
        reference_braid = Enum.at(public_key, idx)
        if invert, do: Braid.invert(reference_braid), else: reference_braid
      end

    Braid.compose(public_part, reduced_private_key)
  end
end
