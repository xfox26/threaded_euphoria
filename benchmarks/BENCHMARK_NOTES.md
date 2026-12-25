# Benchmark Notes — Bugs, Insights & Observations

Registro contínuo de bugs, falhas de execução, observações de ferramental e insights de performance encontrados durante as rodadas de benchmark (`v4.1.0`, `v4.2.0-threaded.3`, `v4.2.0-threaded.5`).

---

## 1. Ambiente & Verificação Estática

- **Host:** Intel(R) Core(TM) i7-10510U CPU @ 1.80GHz (8 logical CPUs), Linux+WSL2 (`x86_64`), `WSLInterop=present`.
- **Toolchain:** `gcc`, `i686-linux-gnu-gcc`, `x86_64-w64-mingw32-gcc`, `i686-w64-mingw32-gcc`.
- **`linux-x86`:** pulado automaticamente (ausência de `/lib/ld-linux.so.2` nativo) para não enviesar comparações `x86 vs x64` com emulação `qemu-i386`.
- **Release `v4.2.0-threaded.5`:** Commit `452a1a8` (2026-12-21), checksums SHA-256 conferidos (`linux-x64`, `linux-x86`, `windows-x64`, `windows-x86`).
- **Static Perf Audit (`audit_perf_symbols.sh --new-root bins/v4.2.0-threaded.5`):** **PASS=30 FAIL=0 SKIP=0**.

---

## 2. Bugs / Pontos de Atenção nos Scripts & Workspace

1. **`run_bench.sh` antigo abortava toda a matriz no primeiro erro:**
   - **Corrigido:** agora registra falhas/timeouts em `results/failures_<ts>.log` e continua.
2. **Runner limitado a 2 versões (`old_st` / `new_mt`):**
   - **Corrigido:** `run_bench.sh`, `lib/gen_md_report.ex` e `lib/gen_html_report.ex` agora suportam N versões sob `bins/` com cache persistente em `results/store/<version>/<os>-<arch>.csv`, `--skip-cached` e `--compare-only`.
3. **`single/ex.err` residual:** erro antigo (`can't find 'bench_common.e'`) de execução manual sem `-i lib`. Ignorado pelo `.gitignore`.
4. **`NOTES_WIN64_X87_FPU.md` ausente:** referência removida do `README.md`.
5. **`run_bench.ps1`:** ainda no formato antigo `-OldRoot`/`-NewRoot` (não alterado nesta rodada por não haver PowerShell no host Linux).

---

## 3. Rodada Completa do Zero (`20261221_172803`)

Comando executado após limpar `results/`:
```bash
./run_bench.sh --default --os all --arch all --mode both --suite all
```
- **Duração:** 45m26s
- **Total de medições:** **1.277 linhas** salvas em `results/store/*/*.csv` e consolidadas em:
  - `results/results_20261221_172803.csv`
  - `results/report_20261221_172803.md`
  - `results/bottlenecks_20261221_172803.md`
  - `results/report_20261221_172803.html`
  - `results/failures_20261221_172803.log`
- **Checksums:** **0 divergências** em todos os pares comparados (`173` em `t.5 vs 4.1.0`, `174` em `t.5 vs t.3 st_*`, `180` em `par_*`, `180` em `rt_*`).

### Única falha encontrada na matriz
- **`TIMEOUT (120s) [v4.1.0 | linux-x64 | euc] single/05_st_cooperative_tasks.ex`**
  - O binário traduzido (`euc`) da versão upstream `v4.1.0` travou/excedeu 120s em tarefas cooperativas no Linux x64 moderno.
  - Tanto `v4.2.0-threaded.3` quanto `v4.2.0-threaded.5` executaram o mesmo teste normalmente (~1 ms).

---

## 4. Resumo Quantitativo por Plataforma e Modo

### `v4.2.0-threaded.5` vs `v4.1.0` (`st_*`, 173 pares)
| Plataforma | Modo | N | Mais lentos (>+5%) | Mais rápidos (<-5%) | Média | Mediana |
|---|---|---:|---:|---:|---:|---:|
| `linux-x64` | `euc` | 28 | 7 | 9 | +0.1% | -0.5% |
| `linux-x64` | `eui` | 29 | 3 | 21 | **-11.8%** | **-12.8%** |
| `windows-x64` | `euc` | 29 | 3 | 15 | **-7.3%** | **-6.4%** |
| `windows-x64` | `eui` | 29 | 1 | 23 | **-26.1%** | **-22.2%** |
| `windows-x86` | `euc` | 29 | 7 | 10 | -2.8% | -3.0% |
| `windows-x86` | `eui` | 29 | 6 | 22 | **-8.0%** | **-12.6%** |

### `v4.2.0-threaded.5` vs `v4.2.0-threaded.3`
| Suíte | Plataforma | Modo | N | Mais lentos | Mais rápidos | Média | Mediana |
|---|---|---|---:|---:|---:|---:|---:|
| `st_*` | `linux-x64` | `euc` | 29 | 7 | 5 | +4.9% | +2.1% |
| `st_*` | `linux-x64` | `eui` | 29 | 10 | 4 | +1.2% | +0.0% |
| `st_*` | `windows-x64` | `euc` | 29 | 5 | 9 | **-5.7%** | -0.7% |
| `st_*` | `windows-x64` | `eui` | 29 | 14 | 4 | +6.0% | +3.6% |
| `st_*` | `windows-x86` | `euc` | 29 | 4 | 10 | -3.0% | +0.3% |
| `st_*` | `windows-x86` | `eui` | 29 | 18 | 2 | **+8.2%** | **+6.0%** |
| `par_*` | `windows-x86` | `eui` | 30 | 15 | 5 | +4.6% | +4.9% |
| `par_*` | `windows-x86` | `euc` | 30 | 4 | 8 | -2.2% | -2.6% |
| `rt_*` | `linux-x64` | `euc` | 30 | 8 | 13 | -0.7% | -3.5% |
| `rt_*` | `linux-x64` | `eui` | 30 | 12 | 7 | +1.2% | +1.5% |
| `rt_*` | `windows-x64` | `euc` | 30 | 6 | 15 | **-6.8%** | **-6.3%** |
| `rt_*` | `windows-x64` | `eui` | 30 | 7 | 8 | +0.4% | -0.6% |
| `rt_*` | `windows-x86` | `euc` | 30 | 7 | 7 | +2.2% | +0.5% |
| `rt_*` | `windows-x86` | `eui` | 30 | 19 | 1 | **+7.9%** | **+7.3%** |

---

## 5. Bottlenecks & Regressões Prioritárias (Alvos de Correção)

### Prioridade 1 — Overhead de chamada de função / recursão (`t.3 -> t.5`)
A regressão mais consistente de toda a rodada, afetando **todas as plataformas** tanto em `eui` quanto em `euc`:
- `st_01_cpu / recursion_tak_18_12_6` (`eui`):
  - `windows-x86`: `42.21 ms` (`4.1.0`) → `49.83 ms` (`t.3`) → **`72.35 ms` (`t.5`)** (**+71.4% vs 4.1.0 / +45.2% vs t.3**)
  - `linux-x64`: `36.15 ms` (`4.1.0`) → `43.36 ms` (`t.3`) → **`56.02 ms` (`t.5`)** (**+55.0% vs 4.1.0 / +29.2% vs t.3**)
  - `windows-x64`: `46.73 ms` (`4.1.0`) → `47.63 ms` (`t.3`) → **`63.42 ms` (`t.5`)** (**+35.7% vs 4.1.0 / +33.2% vs t.3**)
- `st_07_probes / empty_call_frame_overhead` (`euc`):
  - `linux-x64`: `1.91 ms` (`4.1.0`) → `2.02 ms` (`t.3`) → **`3.07 ms` (`t.5`)** (**+60.8% vs 4.1.0 / +52.1% vs t.3**)
  - `windows-x86`: `1.72 ms` (`4.1.0`) → `1.78 ms` (`t.3`) → **`2.40 ms` (`t.5`)** (**+39.7% vs 4.1.0 / +34.8% vs t.3**)
- Efeitos colaterais prováveis da mesma causa:
  - `st_04_stdlib / std_map_put_get_remove` (`eui`): **+27.2%** (`linux-x64`), **+24.8%** (`windows-x86`) vs `t.3`.
  - `rt_05_try / direct_call_baseline` (`linux-x64 euc`): **+34.9%** (`0.70 ms → 0.94 ms`).

### Prioridade 2 — `peek_poke_buffer_churn` em `linux-x64 euc`
- `st_08_codegen / peek_poke_buffer_churn`: `7.34 ms` (`t.3`) → **`16.68 ms` (`t.5`)** (**+127.3% / 2.27x** vs `t.3`, +27.8% vs `4.1.0`). Regressão aguda e isolada no Linux x64 traduzido.

### Prioridade 3 — `pcre_regex_parse` (`t.3 -> t.5`)
- `par_03_mem / pcre_regex_parse_pool` (`W=8`):
  - `linux-x64 eui`: `59.26 ms` → **`99.16 ms`** (**+67.3%**)
  - `linux-x64 euc`: `21.67 ms` → **`26.20 ms`** (**+20.9%**)
- `par_03_mem / pcre_regex_parse_1t_seq` (`W=1`): `216.76 ms` → **`259.96 ms`** (**+19.9%**) — indica regressão também fora de contenção paralela (alocação/call frame ou PCRE wrapper).

### Prioridade 4 — Regressão geral em `windows-x86 eui` (`t.3 -> t.5`)
- `st_*`: 18/29 mais lentos (**média +8.2%**).
- `rt_*`: 19/30 mais lentos (**média +7.9%**).
- `par_*`: 15/30 mais lentos (**média +4.6%**).
- Investigar se houve mudança de flags de compilação, alocador ou TLS no build `windows-x86 eui.exe` em `t.5`.

### Prioridade 5 — Primitivas de sincronização / IPC pontuais
- `rt_03_sync / cond_var_pingpong`: **+49.4%** (`windows-x86 euc`) e **+46.8%** (`windows-x64 eui`).
- `rt_03_sync / frozen_at_20k_1T`: **+37.3%** (`windows-x64 euc`).
- `par_02_sched / io_mixed_pool_16T`: **+46.4%** (`windows-x86 eui`).

---

## 6. Maiores Ganhos Confirmados (Preservar!)

- **vs `v4.1.0` (`windows-x64 eui`):** `sprintf_tls_collect_storm` (**-89.8% / 10x**), `mixed_alloc_slice_sprintf` (**-85.6% / 7x**), `std_map_put_get_remove` (**-76.5%**), `std_sort_records` (**-64.5%**).
- **vs `v4.1.0` (`linux-x64 eui`):** `int_floor_div_and_bits` (**-65.6%**), `multi_global_rw_hotloop` (**-39.7%**).
- **vs `v4.2.0-threaded.3` (`windows-x64 euc`):**
  - `multi_global_rw_hotloop`: **-72.3%** (`25.32 ms → 7.01 ms`)
  - `spawn_join_250k_shared_freeze`: **-55.8%** (`38.12 ms → 16.86 ms`)
  - `mutex_shared_inc_8T`: **-45.5%** (`21.95 ms → 11.96 ms`)
  - `payload_64KB_seq`: **-29.6%** (`36.11 ms → 25.41 ms`)
- **vs `v4.2.0-threaded.3` (oversubscription):** `cpu_oversub_64T_(8xCPU)` **-26.1%** (`linux-x64 eui`) e **-25.6%** (`windows-x86 eui`).

---

## 7. Rodada `v4.2.0-threaded.6.test` (`20261221_193847`, `--skip-cached`)

Comando executado:
```bash
./run_bench.sh --skip-cached --default --os all --arch all --mode both --suite all
```
- **Duração:** 20m14s (menos da metade do tempo graças ao cache `results/store/`).
- **Static Perf Audit (`audit_perf_symbols.sh`):** **PASS=30 FAIL=0 SKIP=0**.
- **Total consolidado:** **1.829 medições** (4 versões: `v4.1.0`, `v4.2.0-threaded.3`, `v4.2.0-threaded.5`, `v4.2.0-threaded.6.test`).
- **Checksums:** **0 divergências** em todos os pares comparados.
- **Falhas:** apenas o mesmo timeout já conhecido `[v4.1.0 | linux-x64 | euc] single/05_st_cooperative_tasks.ex` (`v4.2.0-threaded.6.test` teve **0 falhas**).
- **Relatórios:**
  - `results/results_20261221_193847.csv`
  - `results/report_20261221_193847.md`
  - `results/bottlenecks_20261221_193847.md`
  - `results/report_20261221_193847.html`

### Evolução dos 13 hotspots sinalizados na rodada anterior (`t.5 -> t.6.test`)
**Todos os 13 hotspots melhoraram significativamente (-13.5% a -55.3%):**

| Plataforma | Modo | Case | `v4.1.0` | `t.3` | `t.5` | **`t.6.test`** | `t.6 vs t.5` |
|---|---|---|---:|---:|---:|---:|---:|
| `windows-x86` | `eui` | `recursion_tak_18_12_6` | 42.21 ms | 49.83 ms | 72.35 ms | **51.72 ms** | **-28.5%** |
| `linux-x64` | `eui` | `recursion_tak_18_12_6` | 36.15 ms | 43.36 ms | 56.02 ms | **43.19 ms** | **-22.9%** |
| `windows-x64` | `eui` | `recursion_tak_18_12_6` | 46.73 ms | 47.63 ms | 63.42 ms | **53.95 ms** | **-14.9%** |
| `linux-x64` | `euc` | `empty_call_frame_overhead` | 1.91 ms | 2.02 ms | 3.07 ms | **1.93 ms** | **-36.9%** |
| `windows-x86` | `euc` | `empty_call_frame_overhead` | 1.72 ms | 1.78 ms | 2.40 ms | **2.03 ms** | **-15.4%** |
| `linux-x64` | `euc` | `peek_poke_buffer_churn` | 13.06 ms | 7.34 ms | 16.68 ms | **7.46 ms** | **-55.3%** |
| `linux-x64` | `eui` | `std_map_put_get_remove` | 26.89 ms | 23.48 ms | 29.87 ms | **22.17 ms** | **-25.8%** |
| `windows-x86` | `eui` | `std_map_put_get_remove` | 33.44 ms | 24.66 ms | 30.76 ms | **25.31 ms** | **-17.7%** |
| `linux-x64` | `eui` | `pcre_regex_parse_pool` | — | 59.26 ms | 99.16 ms | **62.69 ms** | **-36.8%** |
| `linux-x64` | `euc` | `pcre_regex_parse_pool` | — | 21.67 ms | 26.20 ms | **22.67 ms** | **-13.5%** |
| `windows-x86` | `euc` | `cond_var_pingpong` | — | 42.48 ms | 63.46 ms | **49.66 ms** | **-21.7%** |
| `windows-x64` | `eui` | `cond_var_pingpong` | — | 45.82 ms | 67.24 ms | **54.15 ms** | **-19.5%** |
| `windows-x64` | `euc` | `frozen_at_20k_1T` | — | 25.29 ms | 34.73 ms | **27.65 ms** | **-20.4%** |

### Resumo geral `v4.2.0-threaded.6.test` vs `v4.1.0` (`st_*`, 173 pares)
| Plataforma | Modo | Mais lentos (>+5%) | Mais rápidos (<-5%) | Média | Mediana |
|---|---|---:|---:|---:|---:|
| `linux-x64` | `euc` | 7 | 12 | **-5.7%** | -2.2% |
| `linux-x64` | `eui` | 3 | 18 | **-11.5%** | -9.7% |
| `windows-x64` | `euc` | 8 | 12 | -2.1% | -1.7% |
| `windows-x64` | `eui` | 1 | 27 | **-27.1%** | -20.1% |
| `windows-x86` | `euc` | 9 | 10 | +0.4% | -0.6% |
| `windows-x86` | `eui` | 5 | 21 | **-10.6%** | -15.1% |

### Resumo geral `v4.2.0-threaded.6.test` vs `v4.2.0-threaded.5`
- **`rt_*` melhorou em quase todas as plataformas:** `linux-x64 eui` **-6.2%** (16 mais rápidos / 2 mais lentos), `windows-x64 eui` **-4.4%** (15 / 4), `windows-x86 euc` **-2.2%** (10 / 5), `linux-x64 euc` **-1.1%**.
- Destaques em IPC: `mailbox_thread_send_recv` (**-35.5%** `linux-x64 euc`), `chan_select_8_channels` (**-25.2%** `windows-x86 eui`), `payload_4KB_seq` (**-23.4%** `windows-x64 euc` / **-23.3%** `windows-x64 eui`), `chan_select_4_channels` (**-22.6%** `linux-x64 euc`).
- **`st_*`:** `linux-x64 euc` **-4.0%**, `windows-x86 eui` **-1.8%**, `windows-x64 eui` **-1.3%**, mas leve alta em `windows-x64 euc` (**+6.0%**) e `windows-x86 euc` (**+3.9%**).

### Novos pontos de atenção em `v4.2.0-threaded.6.test`
1. **`rt_03_sync / shared_get_20k_1T` — regressão sistemática em todas as plataformas (`t.5 -> t.6.test`):**
   - `windows-x64 euc`: `35.78 ms → 59.31 ms` (**+65.7%**)
   - `linux-x64 euc`: `30.34 ms → 37.61 ms` (**+24.0%**)
   - `windows-x64 eui`: `28.70 ms → 34.53 ms` (**+20.3%**)
   - `linux-x64 eui`: `28.53 ms → 34.03 ms` (**+19.3%**)
2. **`st_07_probes / tight_int_loop_dispatch` (`eui`):**
   - `linux-x64 eui`: `26.25 ms → 33.68 ms` (**+28.3%**)
   - `windows-x64 eui`: `23.75 ms → 29.42 ms` (**+23.9%**)
3. **Bug no próprio benchmark (`rt_02_ipc` / `rt_05_try`) — CORRIGIDO:**
   - Os casos `chan_unbuf_pingpong(...)`, `try_call_ok(...)` e `try_call_caught_err(...)` embutiam a latência formatada (`%.1fus/rtt`, `%.0fus/call`) no nome do `case` CSV.
   - **Não invalidou nenhum teste anterior:** os tempos, métricas e checksums já salvos em `results/store/` estão 100% válidos — apenas o pareamento automático nos relatórios falhava quando o texto em `us` mudava.
   - **Correção aplicada:** nomes fixos em `runtime/02_rt_ipc_throughput_latency.ex` e `runtime/05_rt_try_isolation_cost.ex` (mantendo a latência em linha `[note]` no console) + normalização retrocompatível em `lib/gen_md_report.ex` e `lib/gen_html_report.ex`.
   - **Ganhos revelados após o pareamento (`t.5 -> t.6.test`, via `--compare-only`):**
     - `chan_unbuf_pingpong`: **-42.1%** (`windows-x86 eui`), **-25.4%** (`windows-x86 euc`), **-12.1%** (`windows-x64 eui`).
     - `try_call_caught_err`: **-21.4%** (`windows-x64 eui`), **-20.7%** (`windows-x64 euc`).
     - `try_call_ok`: **-13.9%** (`linux-x64 eui`), **-12.1%** (`windows-x64 euc`).

---

## 8. TODO — Mitigação de *Thermal Throttling* & Intercalamento `ABBA`

- **Observação (`2026-12-21`):** Na triagem de `REPORT_REGRESSIONS_T3_TO_T6.md` em execução controlada `ABBA` (`t.3 → t.6.test → t.6.test → t.3`), a maioria das supostas regressões `P0/P1` (`rt_03_sync/shared_get_20k_1T`, `cond_var_pingpong`, `yield_storm_8T`, `io_mixed_pool_8T`, `file_io_hash_*`, `mandelbrot_static_split`, `win-x86 tight_int_loop_dispatch`, `seq_loop_local_privates`) era artefato de *thermal/turbo throttling* do i7-10510U e comparação não intercalada via `--skip-cached` (`runs=3`). Em `ABBA` limpo, `v4.2.0-threaded.6.test` igualou ou superou `v4.2.0-threaded.3`.
- **Implementar futuramente no `run_bench.sh`:**
  1. Adicionar **pausa térmica configurável** (ex.: `--cooldown <sec>`, padrão `3–5s`) entre suítes/versões para estabilizar o clock turbo entre medições.
  2. Adicionar modo opcional **`--abba`** para intercalar execuções entre duas versões (`A → B → B → A`) em vez de rodar uma versão inteira por vez.
  3. Aumentar `--default` de `runs=3` para `runs=5+` nos casos sub-50ms (reduz jitter de scheduler em `chan_unbuf_pingpong`, `cond_var_pingpong` e probes curtos).


---

## 9. Rodada Unificada (`20261225_151936`, `v4.1.0` × `v4.2.0-threaded.7` × `unreleased`)

Suíte unificada dentro de `threaded_euphoria/benchmarks/` com todas as correções aplicadas:
- `lib/bench_common.e`: `g_timer_buf` pré-alocado (zero `allocate`/`free` em `bench_now()`), novas colunas opcionais `max_s` e `stddev_s` (`CV%`) no CSV.
- `run_bench.sh`: suporte a `--abba` (intercalamento por script), `--cooldown <sec>`, log de `loadavg` e `ST-09`.
- Escala elevada nos 3 probes `< 2 ms`: `st_05_tasks/coop_8_tasks_yield` (`400 → 6000`), `rt_05_try/direct_call_baseline` (`200k → 6M`), `st_07_probes/empty_call_frame_overhead` (`1.5M → 7.5M`).
- Novo `single/09_st_sieve_cow_find.ex` (`sieve8k_cow_find` e `find_from_int_scan`).
- `audit_perf_symbols.sh`: **`PASS=32 FAIL=0 SKIP=0`** (inclui `find_from` sem `fldz` e `-funswitch-loops` em `source/buildsys.e`).
- **Configuração:** `--default --abba --cooldown 1 --os all --arch all --mode both --suite all` (duração: `52m08s`, `1.313` medições, **0 divergências de checksum**).
- **Única falha:** o mesmo timeout já conhecido `[v4.1.0 | linux-x64 | euc] single/05_st_cooperative_tasks.ex`.
- **Relatórios locais:** `benchmarks/results/{results,report,bottlenecks}_20261225_151936.{csv,md,html}`.

### Resumo geral `st_*` (`v4.1.0` → `v4.2.0-threaded.7` → `unreleased`)
| Plataforma | Modo | `t.7 vs 4.1.0` (média / med) | `unreleased vs 4.1.0` (média / med) | `unreleased vs t.7` (média / med) |
|---|---|---|---|---|
| `linux-x64` | `euc` | `-7.4% / -8.4%` | `-4.7% / -4.5%` | `+3.1% / +1.8%` |
| `linux-x64` | `eui` | `-14.7% / -13.9%` | `-13.9% / -13.7%` | `+0.9% / +0.2%` |
| `windows-x64` | `euc` | `-5.7% / -5.0%` | `-5.2% / -4.9%` | `+1.0% / +1.3%` |
| `windows-x64` | `eui` | `-25.3% / -18.1%` | **`-26.7% / -19.9%`** | `-2.4% / -1.6%` |
| `windows-x86` | `euc` | `-4.9% / -2.4%` | `-5.8% / -3.5%` | `-0.9% / +0.2%` |
| `windows-x86` | `eui` | `-14.3% / -16.1%` | **`-15.3% / -16.5%`** | `-1.0% / -1.3%` |

### `ST-09` (`sieve8k_cow_find` e `find_from_int_scan`)
| Plataforma | Modo | Caso | `v4.1.0` | `t.7` | `unreleased` | vs `t.7` | vs `4.1.0` |
|---|---|---|---:|---:|---:|---:|---:|
| `windows-x86` | `euc` | `sieve8k_cow_find` | `88.82 ms` | `85.96 ms` | **`56.88 ms`** | **`-33.8%`** | **`-36.0%`** |
| `windows-x64` | `euc` | `sieve8k_cow_find` | `90.46 ms` | `92.41 ms` | **`74.73 ms`** | **`-19.1%`** | **`-17.4%`** |
| `windows-x64` | `eui` | `sieve8k_cow_find` | `308.18 ms` | `252.44 ms` | **`235.38 ms`** | `-6.8%` | **`-23.6%`** |
| `windows-x86` | `eui` | `find_from_int_scan` | `263.26 ms` | `251.77 ms` | **`218.98 ms`** | **`-13.0%`** | **`-16.8%`** |
| `windows-x64` | `eui` | `find_from_int_scan` | `255.02 ms` | `225.92 ms` | **`204.17 ms`** | **`-9.6%`** | **`-19.9%`** |
| `linux-x64` | `euc` | `find_from_int_scan` | `139.89 ms` | `121.86 ms` | **`149.02 ms`** | **`+22.3%`** | `+6.5%` |

- **Achado cirúrgico (`find_from_int_scan` `linux-x64 euc`, `CV=0.7/0.9%`):** em `v4.2.0-threaded.7`, o header do loop interno (`0x9eb0`) estava alinhado em 16 bytes; em `unreleased`, após remover `fldz`/`fildll`, caiu em `0x9eb2` e o loop interno (`9ebf–9ecf`) cruzou fronteira de 32 bytes (`0x9ec0`).

### Alvos reais (`CV < 10%`) para decidir implementação
1. **`source/be_runtime.c` (`find_from`)**: alinhamento do loop interno em `linux-x64` (`+22.3%`, `CV=0.9%`, `121.86 → 149.02 ms`).
2. **`source/compile.e` (`opFLOOR_DIV`)**: substituir x87 80-bit `EUFLOOR` por divisão inteira exata (`((a + 1) / b) - 1` para `a < 0 && b > 0`) — `int_floor_div_and_bits` está `+17.2%` Win64 `euc` (`CV=1.2%`) e `+10.3%` Linux `euc` (`CV=1.9%`) vs `v4.1.0`.
3. **`source/be_runtime.c` (`RHS_Slice`) / alocador Win32**: `windows-x86 euc aliased_rhs_slice_cow` está **`+39.3%`** (`31.16 → 43.42 ms`, `CV=0.8/0.2%`) vs `v4.1.0`.
4. **Custo de `empty_call_frame_overhead` (`euc`) e `recursion_tak` (`eui`)**:
   - `windows-x86 euc empty_call_frame_overhead`: `+25.9%` (`9.68 → 12.18 ms`, `CV=0.6/3.7%`) vs `v4.1.0`.
   - `eui recursion_tak_18_12_6`: `+5.5%` a `+10.5%` (`CV < 2%`) vs `v4.1.0` nas 3 plataformas.
5. **`string_concat_append_120x`**: `+20.0%` (`windows-x86 eui`, `CV=1.4%`), `+11.6%` (`windows-x64 euc`, `CV=1.9%`) vs `v4.1.0`.
6. **Gaps `eui/euc` (maior potencial absoluto no interpretador)**: `recursion_tak` (`21.6×`), `seq_inplace_mutate_256` (`19.5×`), `empty_call_frame_overhead` (`18.5×`), `tight_int_loop_dispatch` (`11.9×`).
7. **Ruído descartado pelo novo `CV%` (`stddev_s`)**: `cpu_oversub_8T` (`CV=34.1%`), `fpu_sin_cos_sqrt_math` (`CV=34.7%`), `std_sort_records` (`CV=33.7%`), `chan_unbuf_pingpong` (`CV=64.2%`), `cond_var_pingpong` (`CV=34.0%`).

---

## 10. Correções P0 Aplicadas (`find_from` 4× unroll + `opFLOOR_DIV` inteiro exato)

| Alvo | Plataforma | Modo | `v4.1.0` | `t.7` | **Novo** | vs `t.7` | vs `v4.1.0` |
|---|---|---|---:|---:|---:|---:|---:|
| `int_floor_div_and_bits` | `linux-x64` | `euc` | `11.42 ms` | `16.3 ms` | **`2.9 ms`** | **5.62× (−82.2%)** | **3.94× (−74.6%)** |
| `int_floor_div_and_bits` | `windows-x64` | `euc` | `11.47 ms` | ~`13.4 ms` | **`3.9 ms`** | **3.44× (−70.9%)** | **2.94× (−66.0%)** |
| `int_floor_div_and_bits` | `windows-x86` | `euc` | — | — | **`3.4 ms`** | — | — |
| `find_from_int_scan` | `linux-x64` | `euc` | `139.89 ms` | `123.0 ms` | **`64.2 ms`** | **1.92× (−47.8%)** | **2.18× (−54.1%)** |
| `sieve8k_cow_find` | `linux-x64` | `euc` | `85.49 ms` | `73.5 ms` | **`49.2 ms`** | **1.49× (−33.1%)** | **1.74× (−42.4%)** |
| `find_from_int_scan` | `linux-x64` | `eui` | `238.13 ms` | `210.2 ms` | **`156.8 ms`** | **1.34× (−25.4%)** | **1.52× (−34.2%)** |
| `find_from_int_scan` | `windows-x64` | `euc` | `147.05 ms` | `137.28 ms` | **`69.2 ms`** | **1.98× (−49.6%)** | **2.13× (−52.9%)** |
| `sieve8k_cow_find` | `windows-x64` | `euc` | `90.46 ms` | `92.41 ms` | **`51.0 ms`** | **1.81× (−44.8%)** | **1.77× (−43.6%)** |
| `find_from_int_scan` | `windows-x64` | `eui` | `255.02 ms` | `225.92 ms` | **`166.1 ms`** | **1.36× (−26.5%)** | **1.54× (−34.9%)** |
| `find_from_int_scan` | `windows-x86` | `euc` | `153.10 ms` | `149.61 ms` | **`74.6 ms`** | **2.01× (−50.1%)** | **2.05× (−51.3%)** |
| `sieve8k_cow_find` | `windows-x86` | `euc` | `88.82 ms` | `85.96 ms` | **`40.7 ms`** | **2.11× (−52.7%)** | **2.18× (−54.2%)** |
| `find_from_int_scan` | `windows-x86` | `eui` | `263.26 ms` | `251.77 ms` | **`187.9 ms`** | **1.34× (−25.4%)** | **1.40× (−28.6%)** |

---

## 11. Correções P1 Aplicadas (`be_alloc.c`, `be_runtime.c` `RHS_Slice`, `be_execute.c`)

- `source/be_alloc.c`: `eu_alloc_thread_init()` marcado `noinline, cold` (`EFree` TEB loads `2 → 1`; hot path de `EMalloc` = `1`).
- `source/be_runtime.c`: `slice_tgt` cacheado em `RHS_Slice()` (`5 → 1` load TEB em Win86 & Win64) + *unroll* 4× do loop de cópia.
- `source/be_execute.c`: guard inline `resident_task != EU_CURRENT_TASK` antes de `restore_privates()` em `L_RETURNF`/`L_RETURNP`.

| Benchmark | Plataforma | Modo | `v4.1.0` | `t.7` | Antes (P0) | **Agora (P1)** | vs antes | vs `t.7` | vs `v4.1.0` |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| `aliased_rhs_slice_cow` | `windows-x86` | `euc` | `31.16 ms` | `43.03 ms` | `43.42 ms` | **`39.5 ms`** | **`−9.0%`** | **`−8.2%`** | `+26.8%` |
| `aliased_rhs_slice_cow` | `windows-x64` | `euc` | `34.57 ms` | `32.41 ms` | `33.19 ms` | **`30.9 ms`** | **`−6.9%`** | **`−4.7%`** | **`−10.6%`** |
| `seq_alloc_append_nested` | `windows-x86` | `euc` | `22.56 ms` | `22.94 ms` | `26.15 ms` | **`23.5 ms`** | **`−10.1%`** | `+2.4%` | `+4.2%` |
| `seq_alloc_append_nested` | `windows-x64` | `euc` | `16.95 ms` | `18.18 ms` | `17.24 ms` | **`16.6 ms`** | **`−3.7%`** | **`−8.7%`** | **`−2.1%`** |
| `empty_call_frame_overhead` | `windows-x86` | `euc` | `9.68 ms` | `11.07 ms` | `12.18 ms` | **`11.3 ms`** | **`−7.2%`** | `+2.1%` | `+16.7%` |
| `empty_call_frame_overhead` | `windows-x64` | `euc` | `16.22 ms` | `16.84 ms` | `14.91 ms` | **`16.0 ms`** | `+7.3%` | **`−5.0%`** | **`−1.4%`** |

*(Nota: os 5 loads `%fs:`/`%gs:` restantes em `EMalloc` estão no caminho frio `Out_Of_Space()` inlined pelo GCC.)*

---

## 12. Correções P2 Aplicadas (`Concat()` `EXTRA_EXPAND` + `f_pb_free[17]` + `restore_privates` `noinline, cold`)

- `source/be_runtime.c` (`Concat`): crescimento amortizado in-place via `EXTRA_EXPAND` + `ERealloc` + `postfill` quando `a_obj == *target && a_obj != b_obj && a->ref == 1` (eliminando realocações lineares `NewS1(na+nb)` e chamadas elemento-a-elemento a `Append()`).
- `source/be_tls.h` + `source/be_execute.c`: cache *free-list* per-thread `f_pb_free[17]` em `eu_rt_tls_t` para `save_private_block()` / `load_private_block()` (passando `tls` por parâmetro), limpeza completa no teardown de workers e `restore_privates()` marcado `noinline, cold` (`do_exec` mantido em **`1`** load TEB em Win64/Win86).

### `string_concat_append_120x` (6/6 superando `v4.1.0` e `t.7`, `chk=2708000`)
| Plataforma | Modo | `v4.1.0` | `t.7` | Antes (P1) | **Agora (P2)** | vs antes | vs `t.7` | vs `v4.1.0` |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| `linux-x64` | `euc` | `6.20 ms` | `7.24 ms` | `7.66 ms` | **`5.7 ms`** | **`−25.6%`** | **`−21.3%`** | **`−8.1%`** |
| `linux-x64` | `eui` | `12.68 ms` | `11.69 ms` | `13.08 ms` | **`10.1 ms`** | **`−22.8%`** | **`−13.6%`** | **`−20.3%`** |
| `windows-x64` | `euc` | `10.98 ms` | `11.87 ms` | `12.26 ms` | **`9.3 ms`** | **`−24.1%`** | **`−21.6%`** | **`−15.3%`** |
| `windows-x64` | `eui` | `13.90 ms` | `14.81 ms` | `14.42 ms` | **`12.0 ms`** | **`−16.8%`** | **`−19.0%`** | **`−13.7%`** |
| `windows-x86` | `euc` | `14.02 ms` | `13.22 ms` | `14.28 ms` | **`10.4 ms`** | **`−27.2%`** | **`−21.3%`** | **`−25.8%`** |
| `windows-x86` | `eui` | `13.17 ms` | `16.03 ms` | `15.81 ms` | **`11.9 ms`** | **`−24.7%`** | **`−25.8%`** | **`−9.6%`** |

*(Nota sobre `recursion_tak_18_12_6` em `eui`: permaneceu estável em `51.8 ms` Linux / `55.4 ms` Win64 / `59.8 ms` Win86, indicando que o custo dominante é o despacho/cópia de frame de bytecode em `do_exec`, não `malloc`/`free`.)*

---

## 13. `recursion_tak_18_12_6` — Nível 1 Implementado & Nota para Estudo Futuro (Nível 3)

### Nível 1: Fast-path inline LIFO em `L_RETURNF`/`L_RETURNP` (`source/be_execute.c`)
Quando `top == (object)sub && sub->u.subp.saved_privates != NULL && sub->u.subp.saved_privates->task_number == EU_CURRENT_TASK`:
- Mantém `sub->u.subp.resident_task = EU_CURRENT_TASK` (evita flip-flop `-1` → `EU_CURRENT_TASK`).
- Faz pop direto do topo de `saved_privates`, restaura privates/temps inline e devolve o bloco para `_eu_tls->f_pb_free[pb_sz]` (sem chamar `restore_privates()` `noinline, cold` e sem novo load TEB).

| Plataforma | Modo | `v4.1.0` | Antes (P2) | **Agora (Nível 1)** | `t.7` (ABBA) |
|---|---|---:|---:|---:|---:|
| `linux-x64` | `eui` | `46.30 ms` | `51.8 ms` | **`45.0–47.2 ms`** (`min 45.0 ms`) | `45.9–46.6 ms` |
| `windows-x64` | `eui` | `50.74 ms` | `55.4 ms` | **`47.5–52.1 ms`** (`min 47.3 ms`) | `49.8–51.8 ms` |
| `windows-x86` | `eui` | `48.04 ms` | `59.8 ms` | **`50.5 ms`** (`min 49.2 ms`, R1) | `50.4 ms` (`min 50.3 ms`, R1) |

*(R2 em `windows-x86` apresentou spike térmico/scheduler de `86.4 ms`.)*

### Estudo Futuro (Nível 3 — Reescrita Arquitetural de Frames no `eui`)
- **Motivação:** mesmo após o Nível 1 e `f_pb_free[17]`, o gap `eui/euc` permanece ~`20×` em `recursion_tak_18_12_6` e ~`18.5×` em `empty_call_frame_overhead` porque `fe.st[idx].obj` (`INS-009`) é o único slot vivo de variáveis privadas/parâmetros/temps no interpretador.
- **Escopo para estudo futuro:** avaliar viabilidade de migrar os ~150 opcodes de `be_execute.c` para *stack frames* indexados por frame pointer (`fp[offset]`) — eliminando `save_private_block`/`load_private_block` e `sym->next`/`temps`/`next_in_block` pointer chasing em chamadas e recursão (e também considerar o **Nível 2** intermediário: vetor compacto de `object **` por rotina como passo prévio de menor risco).
