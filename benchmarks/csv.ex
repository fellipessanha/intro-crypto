defmodule Bench.Csv do
  @moduledoc "Zero-dependency CSV writer and ASCII summary-table printer."

  @doc """
  Write `rows` (list of maps) to `path` using `headers` (list of atoms) as the
  column order. Creates parent directories as needed.
  """
  def write(path, headers, rows) do
    File.mkdir_p!(Path.dirname(path))

    header_line = Enum.map_join(headers, ",", &to_string/1)

    body =
      Enum.map_join(rows, "\n", fn row ->
        Enum.map_join(headers, ",", fn h -> field(Map.get(row, h)) end)
      end)

    File.write!(path, header_line <> "\n" <> body <> "\n")
    path
  end

  defp field(nil), do: ""
  defp field(v) when is_float(v), do: Float.to_string(Float.round(v, 3))
  defp field(true), do: "true"
  defp field(false), do: "false"
  defp field(v) when is_binary(v), do: maybe_quote(v)
  defp field(v), do: to_string(v)

  defp maybe_quote(s) do
    if String.contains?(s, [",", "\"", "\n"]) do
      "\"" <> String.replace(s, "\"", "\"\"") <> "\""
    else
      s
    end
  end

  @doc """
  Print a fixed-width ASCII table to stdout. `headers` is a list of
  `{key, label}` tuples; each row is a map keyed by the header keys.
  """
  def print_table(title, headers, rows) do
    keys = Enum.map(headers, &elem(&1, 0))
    labels = Enum.map(headers, &elem(&1, 1))

    cell_rows =
      Enum.map(rows, fn row ->
        Enum.map(keys, fn k -> cell(Map.get(row, k)) end)
      end)

    widths =
      [labels | cell_rows]
      |> Enum.zip_with(& &1)
      |> Enum.map(fn col -> col |> Enum.map(&String.length/1) |> Enum.max() end)

    IO.puts("\n== #{title} ==")
    IO.puts(format_row(labels, widths))
    IO.puts(Enum.map_join(widths, "-+-", fn w -> String.duplicate("-", w) end))
    Enum.each(cell_rows, fn r -> IO.puts(format_row(r, widths)) end)
  end

  defp format_row(cells, widths) do
    cells
    |> Enum.zip(widths)
    |> Enum.map_join(" | ", fn {c, w} -> String.pad_trailing(c, w) end)
  end

  defp cell(nil), do: ""
  defp cell(v) when is_float(v), do: Float.to_string(Float.round(v, 2))
  defp cell(v) when is_binary(v), do: v
  defp cell(v), do: to_string(v)
end
