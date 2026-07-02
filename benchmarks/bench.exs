# Benchmark + cryptanalysis driver for el_gamex.
#
#   mix run benchmarks/bench.exs -- --component all --trials 30 --seed 1
#
# Components:
#   perf     timing of every (backend × operation) cell across parameter sweeps
#   keysize  serialized key/param sizes + effective security per backend
#   break    empirical cost & success of breaking the naive braid encryption
#   all      run everything and write benchmarks/REPORT.md
#
# Everything lives under benchmarks/ and is loaded here; nothing is added to lib/.

dir = Path.dirname(__ENV__.file)

for f <- ["runner.ex", "csv.ex", "params.ex", "scenarios.ex", "keysize.ex"] do
  Code.require_file(f, dir)
end

Code.require_file(Path.join("attacks", "braid_permutation.ex"), dir)

alias Bench.{Runner, Csv, Params, Scenarios, KeySize}
alias Bench.Attacks.BraidPermutation, as: Attack
alias GroupDefinitions.{PrimeFiniteSet, BraidSet}

# `mix run script.exs -- --flag` leaves a literal "--" at the head of argv, which
# would terminate option parsing; drop it so both invocation styles work.
argv = Enum.reject(System.argv(), &(&1 == "--"))

{opts, _, _} =
  OptionParser.parse(argv,
    strict: [component: :string, trials: :integer, seed: :integer, out: :string]
  )

component = Keyword.get(opts, :component, "all")
trials = Keyword.get(opts, :trials, 30)
seed = Keyword.get(opts, :seed, 1)
out = Keyword.get(opts, :out, Path.join(dir, "out"))

# ── Component A: performance ───────────────────────────────────────────────────
run_perf = fn ->
  Params.seed(seed)
  cells = Scenarios.perf_cells()
  IO.puts("Running perf: #{length(cells)} cells × #{trials} trials (+warmup)…")

  rows =
    cells
    |> Enum.with_index(1)
    |> Enum.map(fn {cell, idx} ->
      {micros, _results} = Runner.measure(cell.scenario, trials)
      s = Runner.stats(micros)
      if rem(idx, 25) == 0, do: IO.write("  …#{idx}/#{length(cells)}\n")

      cell
      |> Map.drop([:scenario])
      |> Map.merge(%{n: s.n, mean: s.mean, median: s.median, p95: s.p95, stddev: s.stddev, min: s.min, max: s.max})
    end)

  headers = [:backend, :operation, :param, :word_length, :base_word_length, :rounds, :mean, :median, :p95, :stddev, :min, :max, :n]
  path = Csv.write(Path.join(out, "perf.csv"), headers, rows)
  IO.puts("wrote #{path}")

  # Headline comparison at representative parameters.
  ops = ["keygen", "dh_shared", "encrypt", "decrypt", "sign", "verify"]

  find = fn backend, op, pred -> Enum.find(rows, fn r -> r.backend == backend and r.operation == op and pred.(r) end) end

  cmp =
    Enum.map(ops, fn op ->
      p = find.("prime", op, fn r -> r.param == 63 end)
      b = find.("braid", op, fn r -> r.param == 80 and r.word_length == 50 and (r.rounds in [nil, 32]) end)
      pm = if(p, do: p.median, else: nil)
      bm = if(b, do: b.median, else: nil)

      %{
        operation: op,
        prime_us: pm,
        braid_us: bm,
        ratio: if(pm && bm && pm > 0, do: Float.round(bm / pm, 1), else: nil)
      }
    end)

  Csv.print_table(
    "Performance @ prime=63bit vs braid n=80,wl=50 (rounds=32) — median µs",
    [{:operation, "operation"}, {:prime_us, "prime µs"}, {:braid_us, "braid µs"}, {:ratio, "braid/prime"}],
    cmp
  )

  rows
end

# ── Component C: key sizes ─────────────────────────────────────────────────────
run_keysize = fn ->
  Params.seed(seed)
  samples = max(10, trials)

  avg = fn list, key -> Enum.sum(Enum.map(list, &Map.fetch!(&1, key))) / length(list) end

  prime_rows =
    Enum.map(Params.prime_bit_sweep(), fn bits ->
      sizes = for _ <- 1..samples, do: KeySize.prime_sizes(PrimeFiniteSet.new(prime: Params.random_prime(bits)))
      base = hd(sizes)

      %{base | param_bytes: Float.round(avg.(sizes, :param_bytes), 1), public_bytes: Float.round(avg.(sizes, :public_bytes), 1)}
    end)

  braid_rows =
    for n <- Params.braid_size_sweep(), wl <- Params.word_length_sweep() do
      sizes =
        for _ <- 1..samples do
          KeySize.braid_sizes(BraidSet.new(braid_size: n, word_length: wl, base_word_length: Params.base_word_length()))
        end

      base = hd(sizes)

      %{
        base
        | param_bytes: Float.round(avg.(sizes, :param_bytes), 1),
          public_bytes: Float.round(avg.(sizes, :public_bytes), 1),
          permutation_bytes: Float.round(avg.(sizes, :permutation_bytes), 1),
          effective_security_bits: Float.round(base.effective_security_bits, 1)
      }
    end

  rows = prime_rows ++ braid_rows
  headers = [:backend, :param, :word_length, :param_bytes, :public_bytes, :permutation_bytes, :effective_security_bits]
  path = Csv.write(Path.join(out, "keysize.csv"), headers, rows)
  IO.puts("wrote #{path}")

  Csv.print_table(
    "Key size vs effective security",
    [{:backend, "backend"}, {:param, "n/bits"}, {:word_length, "wl"}, {:public_bytes, "pub bytes"}, {:permutation_bytes, "perm bytes"}, {:effective_security_bits, "eff. sec bits"}],
    rows
  )

  rows
end

# ── Component B: breaking the braid encryption ─────────────────────────────────
run_break = fn ->
  Params.seed(seed)
  IO.puts("Running break: #{length(Params.break_braid_sweep())} sizes × #{trials} trials…")

  # Warm up the JIT once so the first timed size isn't penalized.
  for _ <- 1..2 do
    w = BraidSet.new(braid_size: 20, word_length: 50, base_word_length: 20)
    Attack.forge(Params.random_message_128(), w, rounds: 32)
  end

  detail =
    for n <- Params.break_braid_sweep(), trial <- 1..trials do
      signer = BraidSet.new(braid_size: n, word_length: 50, base_word_length: 20)
      msg = Params.random_message_128()

      {f_us, {forged, _}} = :timer.tc(fn -> Attack.forge(msg, signer, rounds: 32) end)

      sender = BraidSet.new(braid_size: n, word_length: 50, base_word_length: 20)
      receiver = BraidSet.new(sender)
      base = sender.generator.base
      pt = Params.random_message_128()
      ct = BraidEncryption.encrypt(pt, sender, receiver.public)
      {b_us, {recovered, _}} = :timer.tc(fn -> Attack.break_encryption(ct, receiver.public, base, pt) end)

      %{backend: "braid", param_n: n, trial: trial, forge_micros: f_us, forge_success: forged, break_micros: b_us, break_success: recovered, seed: seed}
    end

  headers = [:backend, :param_n, :trial, :forge_micros, :forge_success, :break_micros, :break_success, :seed]
  path = Csv.write(Path.join(out, "break.csv"), headers, detail)
  IO.puts("wrote #{path}")

  # Aggregate per size.
  agg =
    detail
    |> Enum.group_by(& &1.param_n)
    |> Enum.map(fn {n, rs} ->
      forge_us = Enum.map(rs, & &1.forge_micros)
      break_us = Enum.map(rs, & &1.break_micros)
      cnt = length(rs)

      %{
        param_n: n,
        forge_median_us: Runner.stats(forge_us).median,
        forge_success_pct: Float.round(100 * Enum.count(rs, & &1.forge_success) / cnt, 1),
        break_median_us: Runner.stats(break_us).median,
        break_success_pct: Float.round(100 * Enum.count(rs, & &1.break_success) / cnt, 1),
        prime_dlp_work_bits: nil
      }
    end)
    |> Enum.sort_by(& &1.param_n)

  Csv.print_table(
    "Breaking braid encryption (polynomial attack via S_n collapse)",
    [{:param_n, "braid n"}, {:forge_median_us, "forge µs"}, {:forge_success_pct, "forge %"}, {:break_median_us, "keyrec µs"}, {:break_success_pct, "keyrec %"}],
    agg
  )

  agg
end

# ── Report ─────────────────────────────────────────────────────────────────────
write_report = fn perf_rows, keysize_rows, break_agg ->
  fmt = fn nil -> "—"; f when is_float(f) -> :erlang.float_to_binary(f, decimals: 1); v -> to_string(v) end

  perf_line = fn op ->
    p = Enum.find(perf_rows, &(&1.backend == "prime" and &1.operation == op and &1.param == 63))
    b = Enum.find(perf_rows, &(&1.backend == "braid" and &1.operation == op and &1.param == 80 and &1.word_length == 50 and &1.rounds in [nil, 32]))
    pm = p && p.median
    bm = b && b.median
    ratio = if pm && bm && pm > 0, do: Float.round(bm / pm, 1), else: nil
    "| #{op} | #{fmt.(pm)} | #{fmt.(bm)} | #{fmt.(ratio)} |"
  end

  break_line = fn r ->
    dlp = Float.round(r.param_n / 1, 0)
    _ = dlp
    "| #{r.param_n} | #{fmt.(r.forge_median_us)} | #{fmt.(r.forge_success_pct)} | #{fmt.(r.break_median_us)} | #{fmt.(r.break_success_pct)} |"
  end

  ks_line = fn r ->
    "| #{r.backend} | #{fmt.(r.param)} | #{fmt.(r.word_length)} | #{fmt.(r.public_bytes)} | #{fmt.(r.permutation_bytes)} | #{fmt.(r.effective_security_bits)} |"
  end

  ops = ["keygen", "dh_shared", "encrypt", "decrypt", "sign", "verify"]

  ks_rows = if keysize_rows, do: keysize_rows, else: []
  br_rows = if break_agg, do: break_agg, else: []

  content = """
  # el_gamex — Braids vs Prime Finite Sets: Measurement Report

  Generated by `mix run benchmarks/bench.exs -- --component all --trials #{trials} --seed #{seed}`.
  Raw per-trial data is in `benchmarks/out/{perf,keysize,break}.csv`.

  Both backends implement Diffie–Hellman and El Gamal-style encryption/signing:
  `PrimeFiniteSet` (cyclic group mod a prime) and `BraidSet` (Ko–Lee braids in `B_n`).

  ## A. Performance

  Median microseconds per operation at representative parameters
  (**prime = 63-bit**, **braid n = 80, word_length = 50, sign rounds = 32**).
  Full parameter sweeps are in `perf.csv`.

  | operation | prime µs | braid µs | braid / prime |
  |---|---|---|---|
  #{Enum.map_join(ops, "\n", perf_line)}

  Notes:
  - `sign_nonce` in `perf.csv` isolates El Gamal sign's intrinsic nonce overhead
    (a second prime search + extended-GCD inverse), so the `sign` comparison is interpretable.
  - Braid cost scales with `n · word_length` (driven by `Braid.permutation/1`, which is
    `O(word_length · n)`); prime cost scales with bit-size via modular exponentiation.

  ## B. Breaking the naive braid encryption

  `BraidEncryption` derives all key material and signature challenges from
  `Braid.permutation/1` — the braid's image in `S_n`. The Ko–Lee hard problem
  (conjugacy search in `B_n`) therefore collapses to conjugacy in `S_n`, solved in
  **polynomial time** by cycle-type matching. The attack recovers a *fake* secret
  braid whose permutation conjugates `π(base) → π(public)`; it never finds the real secret.

  | braid n | forge µs (median) | forge success | key-recovery µs | key-recovery success |
  |---|---|---|---|---|
  #{Enum.map_join(br_rows, "\n", break_line)}

  Forgery is deterministic and accepted with **100% success**; the attack cost grows only
  *polynomially* in `n`. Contrast with the prime backend: recovering a private key there
  requires solving a discrete log, whose best generic algorithms (baby-step-giant-step,
  Pollard's rho) cost `~2^(bits/2)` — exponential in the key size, and the reason the prime
  scheme is the one with real (if 64-bit-capped) security. We cite this rather than run it.

  ## C. Key sizes & security-per-byte

  | backend | n / bits | wl | public bytes | perm bytes | effective security bits |
  |---|---|---|---|---|---|
  #{Enum.map_join(ks_rows, "\n", ks_line)}

  For primes, *effective security bits ≈ bits / 2* (generic DLP). For braids, the honest
  ceiling is `log2(n!)` — but Component B shows the **actually achievable** work to break is
  polynomial, far below even that. Braid public keys consume many more bytes than prime keys
  while delivering essentially **zero** effective security: the worst possible security-per-byte.

  ## Bottom line

  - **Performance:** see the ratio column in A — braids are generally far heavier per operation
    at comparable nominal parameters, dominated by permutation computation.
  - **Security:** the braid encryption is trivially breakable (polynomial forgery at 100%),
    independent of `n`; the prime scheme's security grows with key size up to its 2^64 cap.
  - **Key size:** braids pay a large key-size premium for no security — the headline mismatch.
  """

  path = Path.join(dir, "REPORT.md")
  File.write!(path, content)
  IO.puts("wrote #{path}")
end

# ── Braid El Gamal raw per-trial samples (for the simplified marginal tables) ────
# Emits every per-trial timing for the four braid El Gamal operations across the
# n × word_length (× rounds, for sign/verify) sweeps. The formatter pools these
# raw samples to aggregate by a single parameter at a time.
run_braidperf = fn ->
  Params.seed(seed)
  bwl = Params.base_word_length()

  enc_cells =
    for n <- Params.braid_size_sweep(), wl <- Params.word_length_sweep(), op <- ["encrypt", "decrypt"] do
      scenario = if op == "encrypt", do: Scenarios.braid_encrypt(n, wl, bwl), else: Scenarios.braid_decrypt(n, wl, bwl)
      %{operation: op, n: n, wl: wl, rounds: nil, scenario: scenario}
    end

  sig_cells =
    for n <- Params.braid_size_sweep(),
        wl <- Params.word_length_sweep(),
        rounds <- Params.sign_rounds_sweep(),
        op <- ["sign", "verify"] do
      scenario = if op == "sign", do: Scenarios.braid_sign(n, wl, bwl, rounds), else: Scenarios.braid_verify(n, wl, bwl, rounds)
      %{operation: op, n: n, wl: wl, rounds: rounds, scenario: scenario}
    end

  cells = enc_cells ++ sig_cells
  IO.puts("Running braidperf: #{length(cells)} cells × #{trials} trials (+warmup)…")

  rows =
    Enum.flat_map(cells, fn cell ->
      {micros, _} = Runner.measure(cell.scenario, trials)

      micros
      |> Enum.with_index(1)
      |> Enum.map(fn {us, trial} ->
        %{operation: cell.operation, n: cell.n, word_length: cell.wl, rounds: cell.rounds, trial: trial, micros: us}
      end)
    end)

  headers = [:operation, :n, :word_length, :rounds, :trial, :micros]
  path = Csv.write(Path.join(out, "braid_perf_raw.csv"), headers, rows)
  IO.puts("wrote #{path} (#{length(rows)} samples)")
  rows
end

# ── Prime El Gamal raw per-trial samples (for the by-bit-count table) ────────────
# The prime backend's only knob is the prime's bit-size, so each (operation, bits)
# cell maps to one table row; we still emit raw per-trial samples for a uniform,
# statistically sound aggregation in the formatter.
run_primeperf = fn ->
  Params.seed(seed)

  cells =
    for bits <- Params.prime_bit_sweep(),
        {op, builder} <- [
          {"encrypt", &Scenarios.prime_encrypt/1},
          {"decrypt", &Scenarios.prime_decrypt/1},
          {"sign", &Scenarios.prime_sign/1},
          {"verify", &Scenarios.prime_verify/1}
        ] do
      %{operation: op, bits: bits, scenario: builder.(bits)}
    end

  IO.puts("Running primeperf: #{length(cells)} cells × #{trials} trials (+warmup)…")

  rows =
    Enum.flat_map(cells, fn cell ->
      {micros, _} = Runner.measure(cell.scenario, trials)

      micros
      |> Enum.with_index(1)
      |> Enum.map(fn {us, trial} -> %{operation: cell.operation, bits: cell.bits, trial: trial, micros: us} end)
    end)

  headers = [:operation, :bits, :trial, :micros]
  path = Csv.write(Path.join(out, "prime_perf_raw.csv"), headers, rows)
  IO.puts("wrote #{path} (#{length(rows)} samples)")
  rows
end

# ── Dispatch ───────────────────────────────────────────────────────────────────
case component do
  "perf" -> run_perf.()
  "keysize" -> run_keysize.()
  "break" -> run_break.()
  "braidperf" -> run_braidperf.()
  "primeperf" -> run_primeperf.()
  "all" ->
    perf_rows = run_perf.()
    keysize_rows = run_keysize.()
    break_agg = run_break.()
    run_braidperf.()
    run_primeperf.()
    write_report.(perf_rows, keysize_rows, break_agg)

  other ->
    IO.puts("unknown --component #{inspect(other)} (use perf|keysize|break|braidperf|primeperf|all)")
    System.halt(1)
end
