# Threaded Euphoria Cross-Platform Benchmark Suite (`thread-bench`)

A portable benchmark and bottleneck diagnostic suite (Linux & Windows; x86 & x64; interpreted `eui` and C-translated `euc`) designed to measure and compare multiple Euphoria versions side by side:

1. **Multi-Version Single-Thread Matrix (`single/`):** Compare identical pure-Euphoria programs across all versions in `bins/` (e.g., `v4.1.0`, `v4.2.0-threaded.3`, `v4.2.0-threaded.5`), including surgical micro-probes (`ST-07`, `ST-08`).
2. **32-bit (`x86`) vs. 64-bit (`x64`) Performance:** Quantify where 64-bit (`eudouble` 80-bit `long double`, 8-byte pointers) helps or hurts compared to 32-bit (`double`, 4-byte pointers) on both Linux and Windows.
3. **Multi-Core Scaling & OS Scheduler Oversubscription (`parallel/`):** Compare 1-thread baselines against `N = thread_cpu_count()` logical cores and oversubscription (`2x..32x` CPUs).
4. **Threading Runtime Primitives (`runtime/`):** Quantify spawn/join latency, global snapshot cloning vs. `shared_freeze()`, channel/mailbox/`chan_select` throughput, synchronization contention, hybrid M:N concurrency, and `std/try.e` isolation cost.

---

## Directory Layout

```text
thread-bench/
├── bins/
│   ├── v4.1.0/                             # Upstream single-thread Euphoria 4.1.0
│   │   ├── linux-x86/{bin,include}
│   │   ├── linux-x64/{bin,include}
│   │   ├── windows-x86/{bin,include}
│   │   └── windows-x64/{bin,include}
│   ├── v4.2.0-threaded.3/                  # Threaded Euphoria v4.2.0-threaded.3
│   │   └── ...
│   └── v4.2.0-threaded.5/                  # Threaded Euphoria v4.2.0-threaded.5
│       └── ...
├── lib/
│   ├── bench_common.e                      # High-res monotonic timer, uniform CLI, stats, CSV output
│   ├── workloads.e                         # Pure-Euphoria kernels shared between single/ and parallel/
│   ├── old_glibc_math_shim.c               # glibc 2.31+ __*_finite compatibility shim for v4.1.0 Linux euc
│   ├── gen_md_report.ex                    # Multi-version report_*.md and bottlenecks_*.md generator
│   └── gen_html_report.ex                  # Offline multi-version HTML5 dashboard (interactive Compare selector)
├── single/                                 # Pure Euphoria (NO std/thread.e) — runs on ALL versions
├── parallel/                               # Threaded Euphoria (auto-skipped for versions without std/thread.e)
├── runtime/                                # Threaded Euphoria (auto-skipped for versions without std/thread.e)
├── results/
│   ├── store/                              # Persistent per-version & per-platform CSV cache
│   │   └── <version>/<os>-<arch>.csv
│   ├── results_<ts>.csv                    # Unified multi-version CSV of the run
│   ├── report_<ts>.md                      # Complete Markdown report
│   ├── bottlenecks_<ts>.md                 # Ranked regressions (latest vs baseline & latest vs previous)
│   ├── report_<ts>.html                    # Offline interactive HTML5 dashboard
│   └── failures_<ts>.log                   # Logged timeouts/failures (only created when errors occur)
├── BENCHMARK_NOTES.md                      # Bugs, insights, tooling findings, and bottleneck notes
├── audit_perf_symbols.sh                   # Static binary audit (0 emutls, >=50 do_exec jmp*, 0 asserts, TEB cache)
├── run_bench.sh                            # Automated multi-version matrix runner (Linux + WSL2 Windows)
├── run_bench.ps1                           # Windows PowerShell runner
├── run_bench.bat                           # Windows CMD wrapper forwarding to run_bench.ps1
└── README.md
```

> **Note:** `bins/` and `results/*` are excluded from version control via `.gitignore`.

---

## Quick Start (`run_bench.sh`)

`run_bench.sh` automatically discovers all versions under `./bins/` (sorted naturally with `sort -V`), executes `single/` on every version, executes `parallel/` and `runtime/` on versions with `std/thread.e`, saves each `(version, platform)` into `results/store/<version>/<os>-<arch>.csv`, and generates unified multi-version reports.

```bash
chmod +x run_bench.sh

# Static binary performance regression audit
./audit_perf_symbols.sh --new-root bins/v4.2.0-threaded.5

# Run ALL versions in bins/ at once (fast smoke run)
./run_bench.sh --quick

# Run ALL versions in bins/ (default balanced preset, eui + euc)
./run_bench.sh --default

# Run only a subset of versions or specify a baseline
./run_bench.sh --versions v4.1.0,v4.2.0-threaded.3,v4.2.0-threaded.5 --baseline v4.1.0 --suite single --default

# Reuse cached results from results/store/ (e.g. after adding a new release v4.2.0-threaded.6)
./run_bench.sh --skip-cached --default

# Rebuild reports from results/store/ WITHOUT re-running benchmarks
./run_bench.sh --compare-only
```

### Legacy 2-version override

You can still compare any two arbitrary directories directly:

```bash
./run_bench.sh --old-root bins/v4.1.0 --new-root bins/v4.2.0-threaded.5 --suite single --default
```

> **Failure resilience:** Unlike older versions of the script, `run_bench.sh` logs any benchmark crash, translation error, or timeout into `results/failures_<ts>.log` and continues running the rest of the matrix so all bottlenecks and bugs are captured in one pass.

---

## Generated Reports (`results/`)

1. **`results/store/<version>/<os>-<arch>.csv`** — Persistent per-(version, platform) cache. Each run updates only the `(mode, suite)` rows executed and preserves other cached modes/suites.
2. **`results/results_<ts>.csv`** — Unified CSV merging all selected versions and platforms.
3. **`results/report_<ts>.html`** — Offline interactive HTML5 dashboard with:
   - Live **Compare** selector (`v4.1.0 → v4.2.0-threaded.5`, `v4.2.0-threaded.3 → v4.2.0-threaded.5`, etc.).
   - Interactive **OS / Arch / Mode** filters, Dark/Light theme, and CSV download.
   - Regression radar, cross-platform heatmap, `x86 vs x64` analysis, and `PAR`/`RT` charts.
4. **`results/bottlenecks_<ts>.md`** — Diagnostic Markdown ranking `latest vs baseline`, `latest vs previous` (for `single/`, `parallel/`, and `runtime/`), multi-version matrix, and `x64 vs x86` gaps.
5. **`results/report_<ts>.md`** — Full Markdown summary across all suites and versions.
