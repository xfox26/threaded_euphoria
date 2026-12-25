# Regression Investigation Brief: `v4.2.0-threaded.3` → `v4.2.0-threaded.6.test`

> **Purpose:** Focused handoff report for another AI agent working on the `xfox26/threaded_euphoria` repository.
> Lists every verified performance regression between `v4.2.0-threaded.3` and `v4.2.0-threaded.6.test`, with `v4.1.0` and `v4.2.0-threaded.5` included where available to pinpoint **which release window introduced each regression** (`t.3 → t.5` vs `t.5 → t.6.test`).

---

## Context & Data Provenance

- **Host:** Intel(R) Core(TM) i7-10510U (8 logical CPUs), Linux+WSL2 (`x86_64`), WoW64 interop for Windows.
- **Matrix:** `linux-x64`, `windows-x86`, `windows-x64` × `eui` & `euc` × `single/`, `parallel/`, `runtime/`.
- **Preset:** `--default` (`scale=1.0`, `runs=3`, `warmup=1`, median reported).
- **Correctness:** **0 checksum mismatches** across all pairs; **0 failures** in `t.3`, `t.5`, and `t.6.test`.
- **Static Perf Audit (`audit_perf_symbols.sh`):** `v4.2.0-threaded.6.test` passed **30/30** (0 `emutls`, computed-goto active, TEB cache active, 0 asserts in `NewDouble`).
- **Source CSV (normalized):** `results/results_20261221_200648.csv` (store: `results/store/<ver>/<os>-<arch>.csv`).
- **Overall `t.6.test` vs `t.3` Summary:**
  - `st_*` (174 pairs): `linux-x64 euc` **-2.0%**, `windows-x64 euc` **-0.9%**, `windows-x86 euc` **-0.1%**, `linux-x64 eui` **+2.0%**, `windows-x64 eui` **+3.5%**, `windows-x86 eui` **+5.5%**.
  - `par_*` (180 pairs): `linux-x64 eui` **-2.6%**, `windows-x64 euc` **-2.6%**, `linux-x64 euc` **-1.2%**, `windows-x64 eui` **-0.4%**, `windows-x86 eui` **+5.1%**, `windows-x86 euc` **+6.5%**.

---

## P0 — `rt_03_sync`: Shared-Memory Read/Write & Condvar Regressions (6/6 Targets!)

This is the **strongest, cleanest cross-platform regression** in `v4.2.0-threaded.6.test`, and most of it was **newly introduced between `t.5` and `t.6.test`**:

| Case | Target | Mode | `t.3` | `t.5` | **`t.6.test`** | `t.6 vs t.3` | `t.6 vs t.5` | Window |
|---|---|---|---:|---:|---:|---:|---:|---|
| `shared_get_20k_1T` | `windows-x64` | `euc` | 40.87 ms | 35.78 ms | **59.31 ms** | **+45.1%** | **+65.7%** | `t.5 → t.6` |
| `shared_get_20k_1T` | `linux-x64` | `euc` | 29.19 ms | 30.34 ms | **37.61 ms** | **+28.8%** | **+24.0%** | `t.5 → t.6` |
| `shared_get_20k_1T` | `windows-x86` | `eui` | 27.35 ms | 28.38 ms | **32.40 ms** | **+18.5%** | **+14.2%** | `t.5 → t.6` |
| `shared_get_20k_1T` | `linux-x64` | `eui` | 28.72 ms | 28.53 ms | **34.03 ms** | **+18.5%** | **+19.3%** | `t.5 → t.6` |
| `shared_get_20k_1T` | `windows-x86` | `euc` | 33.24 ms | — | **38.84 ms** | **+16.8%** | — | `t.3 → t.6` |
| `shared_get_20k_1T` | `windows-x64` | `eui` | 30.30 ms | 28.70 ms | **34.53 ms** | **+14.0%** | **+20.3%** | `t.5 → t.6` |
| `cond_var_pingpong` | `windows-x86` | `eui` | 62.29 ms | 64.70 ms | **82.56 ms** | **+32.5%** | **+27.6%** | `t.5 → t.6` |
| `cond_var_pingpong` | `windows-x64` | `euc` | 34.54 ms | 26.15 ms | **41.55 ms** | **+20.3%** | **+58.9%** | `t.5 → t.6` |
| `cond_var_pingpong` | `windows-x64` | `eui` | 45.82 ms | 67.24 ms | **54.15 ms** | **+18.2%** | -19.5% | `t.3 → t.5` (partial fix) |
| `cond_var_pingpong` | `windows-x86` | `euc` | 42.48 ms | 63.46 ms | **49.66 ms** | **+16.9%** | -21.7% | `t.3 → t.5` (partial fix) |
| `shared_add_1T` | `windows-x86` | `euc` | 6.42 ms | 6.46 ms | **7.54 ms** | **+17.3%** | **+16.7%** | `t.5 → t.6` |
| `shared_add_1T` | 4 other combos | both | — | — | — | **+8.5%..+10.6%** | — | `t.5 → t.6` |
| `frozen_at_20k_1T` | 4 combos (`win-x86/x64`, `lin-x64`) | both | — | — | — | **+9.4%..+17.0%** | — | both |
| `mutex_shared_inc_1T` | 3 combos (Windows) | both | — | — | — | **+7.1%..+18.9%** | — | both |

**What to inspect in `threaded_euphoria`:**
1. Diff `shared_get()` and `shared_add()` implementations (plus `frozen_at()` and `eu_shared_*` helpers) between `t.5` and `t.6.test`. Look for extra locking, memory barrier (`__atomic_*` / `seq_cst` vs `acquire`/`relaxed`), validation, refcounting, or non-inlined wrapper overhead added on the 1T uncontended fast path.
2. Check Windows condition variable (`cond_wait`/`cond_signal` or `SRWLOCK`/`CONDITION_VARIABLE`/pthread-win32) changes between `t.3`, `t.5`, and `t.6.test`.

---

## P0 — `par_02_sched` & `par_04_io`: Yield Storm, Mixed I/O & Windows x86 Parallel

Recurring regressions in `parallel/`:

| Case | Affected Targets | Worst Case | `t.3` | `t.5` | **`t.6.test`** | `t.6 vs t.3` |
|---|---|---|---:|---:|---:|---:|
| `yield_storm_8T` | **4/6** (`lin-x64 euc/eui`, `win-x86 euc/eui`) | `linux-x64 euc` | 12.27 ms | 14.88 ms | **16.93 ms** | **+38.0%** |
| `io_mixed_pool_32T` | **3/6** (`win-x86 euc/eui`, `win-x64 eui`) | `windows-x86 euc` | 38.49 ms | 44.35 ms | **55.70 ms** | **+44.7%** |
| `io_mixed_pool_48T` | **3/6** (`win-x64 eui`, `win-x86 euc`, `lin-x64 euc`) | `windows-x64 eui` | 26.58 ms | 29.08 ms | **35.72 ms** | **+34.4%** |
| `io_mixed_pool_16T` | **2/6** (`win-x86 eui`, `win-x64 euc`) | `windows-x86 eui` | 53.48 ms | — | **69.72 ms** | **+30.4%** |
| `io_mixed_pool_8T` | **2/6** (`win-x86 eui`, `win-x64 euc`) | `windows-x86 eui` | 105.91 ms | 119.54 ms | **145.80 ms** | **+37.7%** |
| `file_io_hash_chan_select` | `windows-x86 euc` | `windows-x86 euc` | 77.55 ms | 75.20 ms | **117.31 ms** | **+51.3%** (`+56.0%` vs `t.5`) |
| `file_io_hash_pool` | **3/6** (`win-x86 euc/eui`, `win-x64 eui`) | `windows-x86 euc` | 66.25 ms | 69.59 ms | **92.54 ms** | **+39.7%** (`+33.0%` vs `t.5`) |
| `pcre_regex_parse_pool` (`W=8`) | **4/6** (`win-x86 eui/euc`, `win-x64 eui`, `lin-x64 eui`) | `windows-x86 eui` | 68.42 ms | 76.16 ms | **92.84 ms** | **+35.7%** |
| `mandelbrot_static_split` (`W=8`) | **3/6** (`win-x86 eui`, `lin-x64 euc/eui`) | `windows-x86 eui` | 95.23 ms | 120.75 ms | **127.07 ms** | **+33.4%** |

**What to inspect in `threaded_euphoria`:**
1. Scheduler `yield` / task park-unpark path (explains `yield_storm_8T` +38.0% and `yield_storm_128T` +10.7% avg).
2. Blocking I/O / thread-pool wakeup & `chan_select` on Windows (especially `windows-x86`!).
3. Why `windows-x86` regressed broadly on `par_*` (`euc` **+6.5% mean**, `eui` **+5.1% mean**) while `linux-x64` and `windows-x64` were slightly **faster** overall (`-0.4%` to `-2.6%`). Check compiler flags, spin/backoff constants, or MinGW 32-bit runtime differences.

---

## P1 — `rt_02_ipc / chan_unbuf_pingpong` on Windows (3/4 Windows Combos)

| Target | Mode | `t.3` | `t.5` | **`t.6.test`** | `t.6 vs t.3` | `t.6 vs t.5` |
|---|---|---:|---:|---:|---:|---:|
| `windows-x86` | `eui` | 10.15 ms | 24.43 ms | **14.15 ms** | **+39.5%** | -42.1% |
| `windows-x64` | `eui` | 6.47 ms | 9.29 ms | **8.16 ms** | **+26.1%** | -12.1% |
| `windows-x86` | `euc` | 8.18 ms | 13.48 ms | **10.05 ms** | **+22.9%** | -25.4% |

*(Huge recovery from `t.5` to `t.6.test`, but still 23%–40% slower than `t.3` on Windows.)*

---

## P1 — Cross-Platform Single-Thread Regressions (`st_*`)

| Recurring Hits | Suite / Case | Avg Delta (`t.6 vs t.3`) | Worst Target/Mode | Notes |
|---|---|---:|---|---|
| **5/6** | `st_03_tls/seq_loop_local_privates` | **+8.5%** | `win-x64 euc` / `win-x86 euc` (**+10.0%**) | Check local sequence mutation/bounds/refcount fast path |
| **4/6** | `st_06_ffi/c_func_libc_abs` | **+12.6%** | `linux-x64 euc` (**+14.0%**) | Check `call_c()` / FFI wrapper diff between `t.3` and `t.6.test` |
| **4/6** | `st_01_cpu/fp_trig_double_cache` | **+9.9%** | `windows-x86 eui` (**+15.2%**) | Check `NewDouble`/double cache path |
| **4/6** | `st_08_codegen/peek_poke_buffer_churn` | **+9.4%** | `windows-x86 eui` (**+13.1%**) | Note: `linux-x64 euc` spiked to 16.68 ms in `t.5`, recovered to 7.46 ms in `t.6.test` |
| **4/6** | `st_02_mem/sprintf_tls_collect_storm` | **+6.9%** | `windows-x64 euc` (**+8.7%**) | Still massively faster than `v4.1.0` (`-92%` on `win-x64 eui`!) |
| **4/6** | `st_08_codegen/int_arith_branch_chain` | **+6.5%** | `linux-x64 euc` / `win-x64 euc` (**+7.0%**) | Mild broad overhead |
| **4/6** | `st_04_stdlib/pcre_regex_find_captures` | **+6.4%** | `windows-x64 euc` (**+7.7%**) | Same root likely impacts `par_03_mem/pcre_regex_parse_pool` |
| **3/6** | `st_07_probes/empty_call_frame_overhead` | **+20.4%** | `windows-x64 euc` (**+41.5%**: 2.08 → 2.94 ms) | `linux-x64 euc` recovered (`3.07 → 1.93 ms`), Windows still elevated |
| **4/6** | `rt_05_try/direct_call_baseline` | **+11.8%** | `windows-x86 eui` (**+25.6%**: 9.25 → 11.62 ms) | Related to call-frame overhead |
| **3/6** | `st_01_cpu/recursion_tak_18_12_6` | **+11.7%** | `windows-x86 euc` (**+16.4%**: 2.00 → 2.33 ms) | `win-x64 eui`: 47.63 → 53.95 ms (**+13.3%**); `t.5` was much worse (72.35 ms on `win-x86 eui`) |
| **3/6** | `st_01_cpu/int_primes_trial_div` | **+13.0%** | `windows-x86 euc` (**+25.4%**: 10.10 → 12.67 ms) | Check `euc` integer loop codegen on MinGW x86 |
| **2/6** | `st_05_tasks/coop_8_tasks_yield` | **+26.2%** | `linux-x64 eui` (**+38.8%**: 0.95 → 1.31 ms) | Cooperative fiber switch overhead |
| **2/6** | `st_07_probes/tight_int_loop_dispatch` | **+9.4%** | `linux-x64 eui` (**+13.3%**: 29.73 → 33.68 ms) | Regressed sharply from `t.5 → t.6.test` (`+28.3%` `lin-x64`, `+23.9%` `win-x64`) |

---

## Suggested Reproduction & Triage Commands (in `thread-bench`)

```bash
# Quick re-check of a single regression after a fix (replace <new_ver>):
./run_bench.sh --versions v4.2.0-threaded.3,<new_ver> --baseline v4.2.0-threaded.3 \
  --skip-cached --suite runtime --os all --mode both --default

# Rebuild comparative report from cached store without re-running benchmarks:
./run_bench.sh --compare-only --os all --arch all --mode both --suite all

# Static binary audit on any new build:
./audit_perf_symbols.sh --new-root bins/<new_ver>
```

## Key Takeaway for Triage Order
1. **Start with `rt_03_sync` (`shared_get`, `shared_add`, `frozen_at`, `cond_var_pingpong`)** — clearest **6/6** regression introduced directly in `t.5 → t.6.test`.
2. **Check `st_07_probes/tight_int_loop_dispatch` (`eui`)** — sharp `t.5 → t.6.test` regression (+28.3% `linux-x64`, +23.9% `windows-x64`).
3. **Audit Windows `x86` build/runtime flags** — `windows-x86` accounts for the majority of remaining `par_*` and `st_*` regressions vs `t.3`.
4. **Audit `call_c()` (`c_func_libc_abs`, 4/6)**, **local sequence ops (`seq_loop_local_privates`, 5/6)**, and **call frames (`empty_call_frame_overhead` / `direct_call_baseline` / `recursion_tak`)**.
5. **Re-run `yield_storm` & `io_mixed_pool` + `file_io_hash_*`** to isolate scheduler yield/wakeup regressions.
