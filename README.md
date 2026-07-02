# ElGamex

A learning-oriented Elixir implementation of ElGamal-style public-key
cryptography over two very different groups: the classic multiplicative group
of integers mod a prime, and the (non-commutative) **braid group** `B_n` via
the Ko–Lee key exchange.

> ⚠️ This is a study project, not a secure library. The braid schemes in
> particular collapse their security down to the symmetric group `S_n` (see the
> module docs in `lib/braid_encryption.ex`). Do not use it to protect anything.

## A quick intro to Elixir

[Elixir](https://elixir-lang.org) is a functional, dynamically-typed language
that runs on the Erlang VM (BEAM). A few things that shape the code in this
repo:

- **Everything is immutable.** You don't mutate a braid word; you build a new
  one. Transformations are expressed as pipelines with the `|>` operator, which
  feeds the value on the left as the first argument on the right.
- **Pattern matching and multiple function clauses** replace most `if`/`switch`
  branching. You'll see functions like `encrypt/4` defined several times, each
  clause matching a different shape of input (a binary vs. a number, a specific
  struct, etc.). The compiler picks the first clause that matches.
- **Guards** (`when is_binary(x)`, `when l_size == r_size`) add extra conditions
  to a clause.
- **Binaries / bitstrings are first-class.** Braid words here are packed into
  bitstrings and taken apart with the `<<pattern>>` syntax — this is how the
  code slices messages into fixed-bit chunks and XORs them.
- **The standard library and OTP** provide the crypto primitives (`:crypto`,
  `:rand`) and data tools used throughout; no third-party dependencies are
  required.
- **`mix`** is the build tool: `mix deps.get`, `mix compile`, `mix test`,
  `mix format`.

If you can read a pipeline and know that a function can have several
pattern-matched clauses, the rest of the codebase follows.

## What this repository contains

The core abstraction is a **group definition**
(`lib/group_definitions/definition.ex`): a behaviour describing a set with a
closed, associative operation that has identity and inverses. Two concrete
groups implement it, and the crypto schemes are written against the abstraction.

| Area | Module | What it does |
|------|--------|--------------|
| Group behaviour | `GroupDefinitions.Definition` | The `new/apply_operation/apply_inverse` contract every group implements. |
| Prime group | `GroupDefinitions.PrimeFiniteSet` | Integers mod a prime; keys, Diffie–Hellman shared secret. |
| Braid group | `GroupDefinitions.BraidSet` | Ko–Lee braid Diffie–Hellman: secrets from two disjoint, commuting subgroups. |
| Braid mechanics | `Braid` | Braid words as packed bitstrings; compose, invert, free-reduce, and the `B_n → S_n` permutation homomorphism. |
| Classic ElGamal | `Encryption` | Encrypt/decrypt and sign/verify over the prime group. |
| Braid ElGamal | `BraidEncryption` | XOR encryption keyed by the shared braid, plus a Fiat–Shamir conjugacy signature. |
| Symmetric toy | `SymmetricalCypher` | Applies a braid word as a sequence of adjacent-block swaps on a message. |
| Primes | `PrimeGenerator` | Miller–Rabin primality (deterministic witnesses up to 2^64) and largest-prime-≤-n. |
| Math helpers | `Utils` | Fast modular exponentiation and modular inverse (Fermat + extended GCD). |

There is also a `benchmarks/` directory with scripts that measure key
generation, encryption performance, and attack/break costs across key sizes;
see `benchmarks/REPORT.md` for the write-up.

## Test structure

Tests live in `test/` and run with `mix test`. `test/test_helper.exs` just
starts ExUnit. Each source module has a matching `_test.exs` file, and the
suite is organized by the layer it exercises rather than by scenario:

- **Primitives** — `braid_test.exs` (12 tests) covers braid construction,
  free reduction, composition, and inversion; `utils_test.exs` checks the
  modular inverse; `prime_generator_test.exs` checks primality and generation
  speed; `symmetrical_cypher_test.exs` (8 tests) checks the swap-based cipher.
- **Group / key exchange** — `braid_set_test.exs` verifies keys come from
  disjoint commuting subgroups; `diffie_helman_test.exs` checks that both
  parties derive the same shared secret, over both the prime and braid groups.
- **End-to-end crypto** — `prime_finite_set_test.exs` and
  `braid_encryption_test.exs` (12 tests) drive full encrypt→decrypt and
  sign→verify round-trips, asserting the ciphertext differs from the plaintext
  and that it decrypts back cleanly.

Tests use randomized inputs (random messages, primes, and braid words) rather
than fixtures, so a passing run exercises many concrete cases. Run everything
with:

```sh
mix test
```
