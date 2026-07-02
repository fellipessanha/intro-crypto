# Formats benchmarks/out/*.csv into LaTeX tables (benchmarks/table.tex) and a
# column-reference companion (benchmarks/tables_overview.md).
#
#   mix run benchmarks/format_tables.exs
#
# One table per algorithm/operation, comparing the prime-finite-set and braid
# backends side by side. Reads only the generated CSVs — no benchmarks are rerun.

dir = Path.dirname(__ENV__.file)
out_dir = Path.join(dir, "out")

# ── Tiny CSV reader (our writer never emits commas inside our data fields) ──────
read_csv = fn name ->
  path = Path.join(out_dir, name)

  unless File.exists?(path) do
    IO.puts("missing #{path} — run `mix run benchmarks/bench.exs -- --component all` first")
    System.halt(1)
  end

  [header | lines] =
    path |> File.read!() |> String.trim() |> String.split("\n")

  headers = String.split(header, ",") |> Enum.map(&String.to_atom/1)

  Enum.map(lines, fn line ->
    values = String.split(line, ",")
    headers |> Enum.zip(values) |> Map.new()
  end)
end

# ── Helpers ─────────────────────────────────────────────────────────────────
esc = fn s -> s |> to_string() |> String.replace("_", "\\_") end

# Show a numeric string trimmed; blanks/empties become "--".
num = fn
  "" -> "--"
  nil -> "--"
  v -> v
end

# Parse an integer field, falling back to `default` for blanks.
int_or = fn
  "", default -> default
  nil, default -> default
  v, _default -> String.to_integer(v)
end

# Nearest-rank percentile over a list of numbers.
percentile = fn list, q ->
  sorted = Enum.sort(list)
  n = length(sorted)
  if n == 0, do: 0, else: Enum.at(sorted, max(1, round(q * n)) - 1)
end

table = fn caption, label, colspec, header_cells, rows ->
  header = Enum.join(header_cells, " & ") <> " \\\\"
  body = Enum.map_join(rows, "\n", fn cells -> Enum.join(cells, " & ") <> " \\\\" end)

  """
  \\begin{table}[htbp]
    \\centering
    \\caption{#{caption}}
    \\label{#{label}}
    \\begin{tabular}{#{colspec}}
      \\toprule
      #{header}
      \\midrule
  #{body}
      \\bottomrule
    \\end{tabular}
  \\end{table}
  """
end

# A table whose body is split into row-groups separated by a \midrule, so the
# reader can see where one operation's block ends and the next begins.
grouped_table = fn caption, label, colspec, header_cells, row_groups ->
  header = Enum.join(header_cells, " & ") <> " \\\\"

  body =
    row_groups
    |> Enum.reject(&(&1 == []))
    |> Enum.map_join("\n    \\midrule\n", fn group ->
      Enum.map_join(group, "\n", fn cells -> "    " <> Enum.join(cells, " & ") <> " \\\\" end)
    end)

  """
  \\begin{table}[htbp]
    \\centering
    \\caption{#{caption}}
    \\label{#{label}}
    \\begin{tabular}{#{colspec}}
      \\toprule
      #{header}
      \\midrule
  #{body}
      \\bottomrule
    \\end{tabular}
  \\end{table}
  """
end

# Statistics over a list of integer microsecond samples.
fmt1 = fn f -> :erlang.float_to_binary(f / 1, decimals: 1) end

sample_stats = fn micros ->
  n = length(micros)
  mean = Enum.sum(micros) / n

  variance =
    if n <= 1, do: 0.0, else: Enum.reduce(micros, 0.0, fn x, a -> a + :math.pow(x - mean, 2) end) / (n - 1)

  %{
    mean: fmt1.(mean),
    median: Integer.to_string(percentile.(micros, 0.5)),
    p95: Integer.to_string(percentile.(micros, 0.95)),
    std: fmt1.(:math.sqrt(variance))
  }
end

# ── Braid El Gamal performance: three marginal tables ──────────────────────────
# Each table varies ONE parameter and pools the raw per-trial samples over the
# others. All four operations appear, grouped (with separators) in this order.
raw = read_csv.("braid_perf_raw.csv")
braid_ops = ["encrypt", "decrypt", "sign", "verify"]
micros_of = fn rows -> Enum.map(rows, &String.to_integer(&1.micros)) end

# Marginal by a chosen key: for each operation, one row per distinct value of
# `field` (parsed by `parse`, sorted), pooling all samples sharing that value.
# `value_cell` turns the raw value into its display string. Operations with no
# value for `field` (e.g. encrypt/decrypt have no rounds) collapse to a single
# row labelled by `na_label`.
marginal = fn rows, ops, field, parse, value_cell, na_label ->
  Enum.map(ops, fn op ->
    op_rows = Enum.filter(rows, &(&1.operation == op))
    values = op_rows |> Enum.map(&Map.fetch!(&1, field)) |> Enum.reject(&(&1 in ["", nil])) |> Enum.uniq()

    case values do
      [] ->
        s = sample_stats.(micros_of.(op_rows))
        [[esc.(op), na_label, s.mean, s.median, s.p95, s.std]]

      vs ->
        vs
        |> Enum.sort_by(parse)
        |> Enum.map(fn v ->
          s = sample_stats.(micros_of.(Enum.filter(op_rows, &(Map.fetch!(&1, field) == v))))
          [esc.(op), value_cell.(v), s.mean, s.median, s.p95, s.std]
        end)
    end
  end)
end

to_int = fn v -> String.to_integer(v) end

by_strand = grouped_table.(
  "Braid El~Gamal performance by strand count $n$ (pooled over word length and " <>
    "rounds). Timings in microseconds ($\\mu$s).",
  "tab:braid-by-strand",
  "lrrrrr",
  ["Operation", "Strand count $n$", "Mean", "Median", "P95", "Std.\\ dev."],
  marginal.(raw, braid_ops, :n, to_int, &Integer.to_string(to_int.(&1)), "--")
)

by_rounds = grouped_table.(
  "Braid El~Gamal performance by round count (pooled over strand count and word " <>
    "length). Encryption/decryption have no rounds. Timings in $\\mu$s.",
  "tab:braid-by-rounds",
  "lrrrrr",
  ["Operation", "Round count", "Mean", "Median", "P95", "Std.\\ dev."],
  marginal.(raw, braid_ops, :rounds, to_int, &Integer.to_string(to_int.(&1)), "n/a")
)

by_wordlen = grouped_table.(
  "Braid El~Gamal performance by word length (pooled over strand count and " <>
    "rounds). Timings in microseconds ($\\mu$s).",
  "tab:braid-by-wordlen",
  "lrrrrr",
  ["Operation", "Word length", "Mean", "Median", "P95", "Std.\\ dev."],
  marginal.(raw, braid_ops, :word_length, to_int, &Integer.to_string(to_int.(&1)), "--")
)

braid_perf_tables = [by_strand, by_rounds, by_wordlen]

# ── Prime El Gamal performance: one table by prime bit-size ─────────────────────
# The prime backend's only parameter is the prime's bit-size, so there is a single
# marginal table; operations are grouped (with separators) in the same order.
prime_raw = read_csv.("prime_perf_raw.csv")
prime_ops = ["encrypt", "decrypt", "sign", "verify"]

by_bits = grouped_table.(
  "Prime finite-set El~Gamal performance by prime bit-size. " <>
    "Timings in microseconds ($\\mu$s); 0 means below the $1\\,\\mu$s timer resolution.",
  "tab:prime-by-bits",
  "lrrrrr",
  ["Operation", "Prime bits", "Mean", "Median", "P95", "Std.\\ dev."],
  marginal.(prime_raw, prime_ops, :bits, to_int, &Integer.to_string(to_int.(&1)), "--")
)

prime_perf_tables = [by_bits]

# ── Key sizes ──────────────────────────────────────────────────────────────────
keysize = read_csv.("keysize.csv")

keysize_cell = fn r ->
  [
    esc.(r.backend),
    num.(r.param),
    num.(r.word_length),
    num.(r.param_bytes),
    num.(r.public_bytes),
    num.(r.permutation_bytes),
    num.(r.effective_security_bits)
  ]
end

# Group: all prime rows, then one group per braid strand count.
prime_group =
  keysize
  |> Enum.filter(&(&1.backend == "prime"))
  |> Enum.sort_by(&String.to_integer(&1.param))
  |> Enum.map(keysize_cell)

braid_groups =
  keysize
  |> Enum.filter(&(&1.backend == "braid"))
  |> Enum.group_by(&String.to_integer(&1.param))
  |> Enum.sort_by(&elem(&1, 0))
  |> Enum.map(fn {_n, rs} ->
    rs |> Enum.sort_by(&int_or.(&1.word_length, 0)) |> Enum.map(keysize_cell)
  end)

keysize_table =
  grouped_table.(
    "Key sizes and effective security under randomized parameters. " <>
      "Sizes in bytes; effective security in bits.",
    "tab:keysize",
    "llrrrrr",
    [
      "Backend",
      "$n$/bits",
      "wl",
      "Param bytes",
      "Public bytes",
      "Perm.\\ bytes",
      "Eff.\\ sec.\\ (bits)"
    ],
    [prime_group | braid_groups]
  )

# ── Breaking the braid encryption (aggregated from per-trial rows) ──────────────
break = read_csv.("break.csv")

break_rows =
  break
  |> Enum.group_by(& &1.param_n)
  |> Enum.map(fn {n, rs} ->
    forge = Enum.map(rs, &String.to_integer(&1.forge_micros))
    keyrec = Enum.map(rs, &String.to_integer(&1.break_micros))
    cnt = length(rs)
    forge_ok = Enum.count(rs, &(&1.forge_success == "true"))
    keyrec_ok = Enum.count(rs, &(&1.break_success == "true"))

    {String.to_integer(n),
     [
       n,
       Integer.to_string(percentile.(forge, 0.5)),
       :erlang.float_to_binary(100 * forge_ok / cnt, decimals: 1),
       Integer.to_string(percentile.(keyrec, 0.5)),
       :erlang.float_to_binary(100 * keyrec_ok / cnt, decimals: 1)
     ]}
  end)
  |> Enum.sort_by(&elem(&1, 0))
  |> Enum.map(&elem(&1, 1))

break_table =
  table.(
    "Breaking the naive braid encryption via the $B_n \\to S_n$ collapse: " <>
      "polynomial-time conjugator recovery. The prime backend has no analogous " <>
      "polynomial break --- recovering a key requires a discrete log, cost " <>
      "$\\sim 2^{b/2}$ for a $b$-bit prime. Median times in $\\mu$s.",
    "tab:break",
    "lrrrr",
    [
      "Braid $n$",
      "Forge median ($\\mu$s)",
      "Forge success (\\%)",
      "Key-rec.\\ median ($\\mu$s)",
      "Key-rec.\\ success (\\%)"
    ],
    break_rows
  )

# ── Assemble table.tex ──────────────────────────────────────────────────────────
header_comment = """
% Generated by `mix run benchmarks/format_tables.exs` from benchmarks/out/*.csv.
% Requires \\usepackage{booktabs} in your preamble.
% Column meanings are documented in benchmarks/tables_overview.md.

"""

tex =
  header_comment <>
    "% ===== Braid El Gamal performance (marginal, pooled raw samples) =====\n" <>
    Enum.join(braid_perf_tables, "\n") <>
    "\n% ===== Prime finite-set El Gamal performance =====\n" <>
    Enum.join(prime_perf_tables, "\n") <>
    "\n% ===== Key sizes =====\n" <>
    keysize_table <>
    "\n% ===== Cryptanalysis =====\n" <>
    break_table

tex_path = Path.join(dir, "table.tex")
File.write!(tex_path, tex)
IO.puts("wrote #{tex_path}")

# ── Companion overview ──────────────────────────────────────────────────────────
overview = """
# Benchmark Tables — Column Reference

`benchmarks/table.tex` is generated by `mix run benchmarks/format_tables.exs`
from the CSVs in `benchmarks/out/`. It needs `\\usepackage{booktabs}` in your
LaTeX preamble. This document explains every column and how each number is
produced. There are **three braid El~Gamal performance tables** (one per braid
parameter), **one prime El~Gamal performance table** (the prime backend has a
single parameter), a **key-size table**, and a **cryptanalysis table**.

The backends:

- **prime** — `GroupDefinitions.PrimeFiniteSet`: a cyclic group of integers
  modulo a prime. Parameterized by the prime's **bit-size**.
- **braid** — `GroupDefinitions.BraidSet`: Ko--Lee braids in the braid group
  `B_n`. Parameterized by the braid index / **strand count `n`**, the secret
  **word length `wl`**, and (for signatures) the **round count**.

All timings come from `:timer.tc/1` (wall-clock **microseconds**, µs). Every
trial **regenerates fresh random parameters and keys**, so the numbers reflect
randomized inputs, not one fixed key. Runs are reproducible from the `--seed`
used when generating the CSVs. Only the operation itself is timed; key
generation happens in an untimed setup step.

## Braid El Gamal performance — three marginal tables

Source: `benchmarks/out/braid_perf_raw.csv`, which holds **every per-trial
timing** for the four braid El~Gamal operations (`encrypt`, `decrypt`, `sign`,
`verify`) across the full `n × word_length` (× `rounds`, for sign/verify) sweep.

Each table varies **one** parameter and **pools the raw samples over the
others**. For example, a row in the *by strand count* table for `sign, n=80`
pools every `sign` sample at `n=80` regardless of word length or rounds, then
computes the statistics below over that pool. All four operations appear in
every table, grouped with a horizontal rule (`\\midrule`) between operations.

Because pooling mixes parameter values that differ in cost (e.g. rounds 8 vs.
32), the **spread (P95, Std. dev.) is wide by design** — it reflects the range
across the pooled dimension, not measurement noise. Read Mean/Median for the
typical cost and the dedicated table when you want a single dimension isolated.

| Column | Meaning | How it is calculated |
|---|---|---|
| **Operation** | `encrypt`, `decrypt`, `sign`, or `verify`. Rows are grouped by operation, separated by a rule. | — |
| **Strand count `n`** / **Round count** / **Word length** | The single parameter that table varies. | Distinct sweep values; rows sorted ascending. In the *by round count* table, encrypt/decrypt have no rounds, so each collapses to one `n/a` row pooled over everything. |
| **Mean** | Arithmetic mean of the pooled per-trial times (µs). | `sum / N`. |
| **Median** | 50th percentile (µs) — robust to GC/scheduler outliers. | Nearest-rank percentile over the pooled, sorted samples. |
| **P95** | 95th percentile (µs). | Nearest-rank 95th percentile of the pool. |
| **Std. dev.** | Sample standard deviation of the pooled times (µs). | `sqrt( Σ(x-mean)² / (N-1) )`. |

Operation → code: `BraidEncryption.encrypt/3`, `decrypt/2`, `sign/3`, `verify/3`.

## Prime El Gamal performance — by prime bit-size

Source: `benchmarks/out/prime_perf_raw.csv`, the per-trial timings for the four
prime El~Gamal operations across the prime **bit-size** sweep. The prime backend
has only one parameter, so a single table suffices — there is nothing to pool
over, and each row is the statistics over that `(operation, bits)` cell's trials.
Operations are grouped (with a rule between them) in the same order as the braid
tables, so the two backends read side by side.

| Column | Meaning | How it is calculated |
|---|---|---|
| **Operation** | `encrypt`, `decrypt`, `sign`, or `verify` (rows grouped, separated by a rule). | — |
| **Prime bits** | The prime's bit-size (the swept parameter). | Sweep value; rows sorted ascending. |
| **Mean / Median / P95 / Std. dev.** | Same statistics as the braid tables (µs), over that cell's per-trial samples. | As above. A value of **0** means the operation ran below the `:timer.tc` 1 µs resolution (prime operations are sub-microsecond at small bit-sizes). |

Operation → code: `Encryption.encrypt/4`, `decrypt/2`, `sign/2`, `verify/5`.
`Encryption.sign/2` includes its intrinsic nonce overhead (a second prime search
+ extended-GCD inverse), which is why signing dominates the prime timings.

## Key-size table

Source: `benchmarks/out/keysize.csv`. Byte sizes are **averaged over the sample
keys** generated per parameter; deterministic fields use a representative key.
Rows are grouped with a rule between the prime block and each braid strand
count, so blocks are easy to scan.

| Column | Meaning | How it is calculated |
|---|---|---|
| **Backend** | `prime` or `braid`. | — |
| **n/bits** | Prime bit-size, or braid index `n`. | Sweep value. |
| **wl** | Braid word length (`--` for prime). | Sweep value. |
| **Param bytes** | Size of the **public parameters** a peer needs. | prime: `(bits(prime)+bits(generator))/8`. braid: `bit_size(base.data)/8` (the public base braid). |
| **Public bytes** | Size of the **public key**. | prime: `bits(public)/8`. braid: `bit_size(public.data)/8`, measured *after* conjugation + free reduction (so it reflects real inflation, not the nominal `wl·bits_per_letter`). |
| **Perm. bytes** | Bytes of the serialized **permutation** that braid key material actually hashes (`--` for prime). | `byte_size(:erlang.term_to_binary(Braid.permutation(public)))`. |
| **Eff. sec. (bits)** | **Effective** security ceiling. | prime: `bits/2` (generic discrete-log cost `~2^{bits/2}`). braid: `log2(n!)` — the honest ceiling, since security collapses to the `S_n` permutation. The *achievable* break (next table) is far cheaper still. |

## Cryptanalysis table (braid only)

Source: `benchmarks/out/break.csv` (per-trial), aggregated here by braid `n`.
The attack exploits the documented `B_n -> S_n` collapse: `BraidEncryption`
hashes only `Braid.permutation/1`, so conjugacy search in `B_n` (hard) degrades
to conjugacy in `S_n` (polynomial, via cycle-type matching). The attacker
recovers a *fake* secret braid whose permutation conjugates the base to the
public key — it never finds the real secret.

| Column | Meaning | How it is calculated |
|---|---|---|
| **Braid n** | Braid index attacked. | Sweep value. |
| **Forge median (µs)** | Median wall-clock to forge a signature `verify/3` accepts. | `:timer.tc` around `Attack.forge/3`; median over trials. |
| **Forge success (%)** | Fraction of trials whose forged signature was accepted. | `accepted / trials × 100`. |
| **Key-rec. median (µs)** | Median wall-clock to recover the XOR key material and decrypt. | `:timer.tc` around `Attack.break_encryption/5`; median over trials. |
| **Key-rec. success (%)** | Fraction of trials where the recovered plaintext matched (known-plaintext oracle). | `recovered / trials × 100`. |

The prime backend has **no** comparable polynomial break: recovering a private
key requires solving a discrete log, whose best generic algorithms
(baby-step-giant-step, Pollard's rho) cost `~2^{bits/2}`. This is stated in the
caption rather than measured.
"""

overview_path = Path.join(dir, "tables_overview.md")
File.write!(overview_path, overview)
IO.puts("wrote #{overview_path}")
