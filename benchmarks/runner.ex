defmodule Bench.Runner do
  @moduledoc """
  Zero-dependency timing harness built on `:timer.tc/1`.

  The experiment regenerates randomized parameters on every trial, so each trial
  is a single "unit of work" rather than a tight repeated loop. We therefore time
  one `op_fun` per trial, discard a few warmup trials to let the BEAM JIT settle,
  force a GC before every timed region to keep collector pauses out of the sample,
  and report robust statistics (median + IQR) alongside the mean.
  """

  @warmup 3

  @doc """
  Run `trials` trials of a scenario described by `{setup_fun, op_fun}`.

  `setup_fun/0` produces a fresh, randomized context (e.g. freshly generated
  keys) and is run *outside* the timed region. `op_fun/1` receives that context
  and performs exactly one unit of work; only `op_fun` is timed. This is what
  isolates slow key generation from per-operation cost.

  Returns `{micros_samples, results}` where `micros_samples` excludes warmup.
  """
  def measure({setup_fun, op_fun}, trials) when is_function(setup_fun, 0) do
    total = trials + @warmup

    samples =
      for i <- 1..total do
        ctx = setup_fun.()
        :erlang.garbage_collect()
        {micros, result} = :timer.tc(fn -> op_fun.(ctx) end)
        {i, micros, result}
      end

    kept = Enum.drop(samples, @warmup)
    micros = Enum.map(kept, fn {_i, m, _r} -> m end)
    results = Enum.map(kept, fn {_i, _m, r} -> r end)
    {micros, results}
  end

  @doc "Summary statistics over a list of microsecond samples."
  def stats([]), do: %{n: 0, mean: 0, median: 0, p95: 0, stddev: 0, min: 0, max: 0}

  def stats(micros) do
    sorted = Enum.sort(micros)
    n = length(sorted)
    mean = Enum.sum(sorted) / n

    variance =
      case n do
        1 -> 0.0
        _ -> Enum.reduce(sorted, 0.0, fn x, acc -> acc + (x - mean) ** 2 end) / (n - 1)
      end

    %{
      n: n,
      mean: Float.round(mean, 2),
      median: percentile(sorted, 0.5),
      p95: percentile(sorted, 0.95),
      stddev: Float.round(:math.sqrt(variance), 2),
      min: List.first(sorted),
      max: List.last(sorted)
    }
  end

  # Nearest-rank percentile on an already-sorted list.
  defp percentile(sorted, q) do
    n = length(sorted)
    rank = max(1, round(q * n)) - 1
    Enum.at(sorted, rank)
  end
end
