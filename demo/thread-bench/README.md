# Threaded Euphoria Benchmark Suite (`demo/thread-bench`)

A cross-platform benchmark suite (Linux & Windows; interpreted `eui` and C-translated `euc`) included with Threaded Euphoria to measure:

1. **Single-Thread Baseline (`single/`):** CPU compute, memory allocation/COW slicing, `EU_TLS` globals vs. locals, `std/regex.e` / `std/map.e` / `std/sort.e`, cooperative `task_*` fibers, C FFI/callbacks, and surgical runtime micro-probes.
2. **Multi-Core Scaling & OS Scheduler Impact (`parallel/`):** 1-thread baseline vs. `N = thread_cpu_count()` logical cores, constant-work oversubscription (`1..32x` CPUs up to 256 concurrent OS threads), blocking I/O latency hiding, isolated per-thread heap scaling, and `chan_select()` file I/O fan-in.
3. **Threading Runtime Primitives (`runtime/`):** Thread spawn/join latency, global snapshot cloning vs. `shared_freeze()`, channel/mailbox/`chan_select()` throughput & payload bandwidth, `shared_add` vs. `mutex` contention, hybrid M:N concurrency (`N` OS threads × `K` cooperative `task_*` fibers), and `std/try.e` isolation cost.

---

## Quick Start

Both runners automatically locate `eui` / `euc` from the unpacked release package (`../../bin`), repository dev build (`../../source/build-*`), or system `PATH`.

### Linux / Unix (`run_bench.sh`)

```bash
cd demo/thread-bench
chmod +x run_bench.sh

# Run full suite (auto-selects eui + euc if gcc is available)
./run_bench.sh --quick

# Run full balanced suite with worker scaling sweep
./run_bench.sh --default --sweep

# Explicit binary directory & heavy C-translated run
./run_bench.sh --bin-dir /path/to/euphoria/bin --mode euc --heavy --sweep
```

### Windows (`run_bench.ps1` / `run_bench.bat`)

```powershell
cd demo\thread-bench

# Run full suite (auto-selects eui.exe + euc.exe if MinGW-w64 gcc is on PATH)
.\run_bench.ps1 -Quick

# Run balanced suite with worker scaling sweep
.\run_bench.ps1 -Default -Sweep

# Run from cmd.exe
run_bench.bat -Mode eui -Suite all -Quick
```

Reports are saved to `results/` (`results_<ts>.csv`, `report_<ts>.md`, and interactive offline `report_<ts>.html`).

---

## Running Individual Benchmarks

Every `.ex` script supports uniform CLI flags (`--quick`, `--default`, `--heavy`, `--scale <f>`, `--runs <N>`, `--warmup <N>`, `--workers <W>`, `--sweep`, `--csv`):

```bash
# Linux
eui -i lib single/01_st_cpu_compute.ex --default
eui -i lib parallel/01_par_cpu_logical_cores.ex --sweep

# Windows (always pass -batch for non-interactive console runs)
eui.exe -batch -i lib parallel\01_par_cpu_logical_cores.ex --sweep
```
