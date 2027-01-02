# Changelog — Euphoria MT

Todas as alterações relevantes do projeto são registradas aqui em ordem cronológica reversa, em sincronia com `project_docs/ai/CHANGELOG.jsonl` e os commits do Git.

---

## 2027-01-02 (Revisão Geral da Documentação: Creole → Markdown, Gerador Unificado, PDF & Handoff `eumt-lsp`)

### Mudanças Principais
- **Migração 100% Creole → GFM Markdown + GitHub Alerts** em todos os **62 módulos de `include/`**, **98 built-ins**, **35 documentos `docs/`** (dividindo o antigo `refman_2.txt` em 8 capítulos em `docs/language/`) e **7 man pages** (`docs/man/*.1`).
- **Correção crítica para o `eumt-lsp`:** removida a linha em branco entre docblocks `--**` e declarações públicas em toda a stdlib (485/695 rotinas antes ficavam sem hover!). Smoke test real com `eumt-lsp/src/parser.e`: `std/thread.e` **63/63** e `std/sequence.e` **39/39** com `creole_hits=0`.
- **Novo gerador unificado em Python 3 stdlib (`tools/build_docs.py` + `tools/build_bundle_docs.py`):** zero dependências externas, HTML responsivo de 3 colunas (Light padrão / Dark), busca instantânea `Ctrl+K` offline (`file://`) e online (`docs.euphoriamt.org`), syntax highlighting + botão Copy, `docs-index.json`, `llms.txt`/`llms-full.txt`, `sitemap.xml`, `print.html` e **PDF** (`euphoriamt-1.0.0-manual.pdf`, 30.001.470 bytes, `%PDF-`).
- **Revisão editorial paralela em 8 shards disjuntos (2 ondas de 4 subagentes):** corrigiu dezenas de divergências código-vs-doc (ex.: stubs `#if 0` em `std/hash.e`, `namespace fenv` e 10 símbolos em `std/fenv.e`, `C_SIZE_T` 32-bit no Win64 em `std/dll.e`, 20 rotinas em `euphoria/debug/debug.e`), adicionou alertas `> [!WARNING]`/`[!TIP]`/`[!IMPORTANT]`/`[!NOTE]` e links `**See Also:**`, e criou novos guias (`docs/guides/threading.md` unificado, `migration_from_oe4.md`, `eumt_lsp.md`, `eucoverage.md`, `docs_generator.md`).
- **Limpeza de legado (`-69.631` linhas):** removidos 52 arquivos obsoletos (`eudoc`/`creole`, `prototype.js`, `scriptaculous.js`, `ewords.txt`, `docs/*.txt`, `docs/THREADING.md`, `docs/manual.af`, `docs/html/`, `docs/images/`, `source/docs.ex`); restaurado `docs/release/1.0.0.txt` (julho/1993).
- **CI/Makefiles:** novos alvos `make docs` e `make docs-check`; `.github/workflows/euphoria.yml` agora usa `tools/build_docs.py` + `weasyprint` (zero clones externos de `OpenEuphoria/eudoc`/`creole`).
- **Handoff `eumt-lsp`:** criado `project_docs/EUMT_LSP_DOCS_HANDOFF.md` com instruções priorizadas para o agente do `eumt-lsp`.

### Verificações
- `tools/verify_code_unchanged.py --base 417a82b9`: **0 diffs executáveis** em todos os 62 arquivos `include/**/*.e`.
- `tools/build_docs.py --strict --check-links`: **exit 0** (0 erros de lint/Creole, 0 links quebrados).
- PDF: `euphoriamt-1.0.0-manual.pdf` gerado via WSL2 `chrome.exe` (**30.001.470 bytes**, header `%PDF-`).
- `make test-threads` **13/13** + `eutest` **13/13 (100% success)**.
- Merge unificado com as 9 extensões do Bundle: **2.884 entradas de busca** (+878 APIs das extensões).
- Smoke test `eumt-lsp/src/parser.e`: `std/thread.e` **63/63**, `std/sequence.e` **39/39**, `creole_hits=0`.

---

## 2027-01-01 (Fase 2 — Repositórios do Ecossistema, Rename `EuphoriaMT` e CI Reativado)

### 9 Extensões Oficiais do Bundle (commits, push e novas tags patch)
- **`eu-json`:** `v0.1.4 → v0.1.5` (`7250aad`, incl. bump interno `0.1.5` em `CMakeLists.txt`, `eujson.h`, `t_json_core.e`, `t_loader_probe.e` e `ci.yml`).
- **`eu-sqlite`:** `v0.1.4 → v0.1.5` (`9a0b088`).
- **`eu-audio`:** `v0.1.2 → v0.1.3`.
- **`EULibCurl`:** `v0.1.3 → v0.1.4`.
- **`paho.mqtt.euphoria`:** `v0.1.3 → v0.1.4`.
- **`eu-lvgl`:** `v0.2.3 → v0.2.4`.
- **`eu-web`:** `v0.2.2 → v0.2.3` (incl. `tools/web_build.ex`).
- **`eu-image`:** `v0.1.0 → v0.1.1` (incl. bump interno `0.1.1`).
- **`eu-crypto`:** `v0.1.0 → v0.1.1` (`03452b9`, incl. bump interno `0.1.1`).
- Em todos os 9 `ci.yml`, o download do compilador passou a usar lookup dinâmico pela API do GitHub apontando para `xfox26/EuphoriaMT`, `v1.0.0` e `euphoriamt-1.0.0-*` (sem short-SHA fixo).

### Repositórios Satélites Locais
- **`eu-ecosystem` (`ba94be5`, local):** sincronizado `build_bundle_docs.py` canônico (Light padrão / Dark) e atualizados specs/templates/`ECOSYSTEM_STATE.json`.
- **`EuArchive` (`a170a5e`, local):** atualizadas referências de marca, URLs e paths de deploy (preservando schema/slug histórico de banco SQLite).
- **`eumt-lsp` (`969da1d`, enviado):** atualizados `ci.yml`, `release.yml` (`xfox26/EuphoriaMT`, `v1.0.0`, `euphoriamt-bundle-1.0.0-*`), `README.md`, `AGENTS.md`, `editors/vscode/`, `scripts/build-lsp.sh` e `src/main.ex`.

### Repositório Principal & CI
- Repositório no GitHub renomeado de `xfox26/threaded_euphoria` para **`xfox26/EuphoriaMT`** e remote local atualizado.
- `bundle.json` e tabela do `README.md` atualizados com as 9 novas tags; gatilhos automáticos (`push`/`pull_request`) reativados em `.github/workflows/ci.yml` (`816b5f27`).

---

## 2027-01-01 (Fase 1 — Renomeação para Euphoria MT 1.0.0)

### Release de consolidação e pausa do CI automático
- Criada e enviada a tag `v4.2.0-threaded.12` no commit `87f67516` consolidando todas as melhorias pré-renomeação.
- Pausados temporariamente os gatilhos automáticos (`push`/`pull_request`) em `.github/workflows/ci.yml` (`workflow_dispatch`-only) até a conclusão das Fases 1 e 2.

### Identidade **Euphoria MT 1.0.0**, `ifdef EUMT` e segurança de bootstrap
- **`source/version.h`:** versão alterada para `1.0.0` (`MAJ_VER=1`, `MIN_VER=0`, `PAT_VER=0`).
- **`source/mkver.c`:** filtro de tag ajustado para `--match 'v<MAJ_VER>.<MIN_VER>.*'`, evitando herdar `v4.2.0-threaded.12` antes da tag `v1.0.0`.
- **`source/configure`:** removidos os 3 bloqueios legados de `MIN_VER = 0` que impediam `--arch` e `-lib-pic` em `1.0.0`.
- **`source/parser.e` & `source/platform.e`:** `EU4`/`EU4_2`/`EU4_2_0` substituídos por **`EUMT`**, **`EUMT_1`**, **`EUMT_1_0`**, **`EUMT_1_0_0`**; todos os `ifdef EU4_2` internos em `source/` e `include/` migrados para `EUMT` preservando bootstrap com OpenEuphoria 4.1.0.
- **Binários, `.rc` e runtime:** atualizados todos os banners `-v`/`--version` (`eui`, `euiw`, `euc`, `eub`, `eubw`, `eubind`, `eushroud`, `eudis`, `eutest`, `eucoverage`, `eudist`), recursos Windows (`version_info.rc`, `*.rc`), prefixos `[Euphoria MT ERROR/WARNING]`, cabeçalho `=== Euphoria MT Dump ===` e campo `"product": "Euphoria MT"` em `--dump-builtins`.

### Documentação (`docs.euphoriamt.org`) — Light (padrão) / Dark alinhado a `euphoriamt.org`
- Reescritos `docs/style.css`, `docs/offline-template.html` e `tools/build_bundle_docs.py` com Ecosystem Bar, Brand Ribbon cyan→indigo, mascote SVG inline oficial, fontes `Inter` / `JetBrains Mono`, alternância **Light (padrão) / Dark** persistida em `localStorage`, `@media print` em claro e remapeamento escuro para `<font color="...">` do Creole.
- Corrigida colisão de nome `docs/release/1.0.0.txt` (RDS 1993 restaurado; novas notas em `docs/release/mt_1.0.0.txt`).
- Adicionados `std/parallel.e`, `std/process.e` e `std/fenv.e` ao `docs/manual.af`; removidos marcadores de conflito git residuais em `docs/refman_2.txt`; modernizados textos, requisitos e links em `docs/`.
- Workflows (`euphoria.yml`, `refresh-bundle.yml`), `source/build.mak`, `Makefile`, `README.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `AGENTS.md` e `demo/threads/` atualizados para `Euphoria MT 1.0.0` e pacotes `euphoriamt-*` / `euphoriamt-bundle-*`.

### Correção real em hardware ARM (`armhf`) — Trampoline nativo ARMv7 em `be_machine.c`
- O teste real no Raspberry Pi 4 (`ssh nas`) revelou falha em `t_thread_ffi.e` e `t_foreign_callback.e` no `linux-arm` (`CallBack routine id patch failed: missing magic (9)` sob GCC 14 `arm-linux-gnueabihf`).
- Implementado trampoline nativo **ARMv7 AAPCS de 92 bytes** (`#elif defined(EARM)` em `source/be_machine.c:2941-2977`), espelhando o fix `INS-034` do `arm64`.

### Verificação Completa (Fase 1)
- **`linux-x64`:** 9/9 banners `-v`, `--dump-builtins`, `make test-threads` **13/13**, `eutest` **20/20** (incl. 6 `control.err` atualizados), **TSan 4/4**, **ASan 4/4**, manual HTML + Bundle **224/224 páginas** com `href="ext/index.html"` e `data-theme="light"`.
- **`windows-x64`:** 5/5 banners `-v`, `eui.exe -batch` **7/7** (incl. `t_cli_tooling.e`).
- **Raspberry Pi 4 `linux-arm64` (`aarch64`):** 9/9 banners `-v`, `--dump-builtins`, `eui` **10/10**, `euc` **9/9**, `sleep_10x10ms=0.110s` (`binary128` F16B).
- **Raspberry Pi 4 `linux-arm` (`armhf`):** 9/9 banners `-v`, `--dump-builtins`, `eui` **10/10** (incl. `t_thread_ffi.e` e `t_foreign_callback.e` após trampoline ARMv7), `eubind -out` + `eub` **2/2**.

---

## 2026-12-31

### Nova rodada completa de benchmark vs. OpenEuphoria 4.2.0 vanilla (`0b9e2ea2`) e atualização do `README.md`
- Compilado `oe4.2.0-vanilla` (`0b9e2ea2`, baseline `fdac8fd9` + fixes GCC 14) com o mesmo toolchain (`GCC 14.2.0` / `MinGW-w64 14-win32`) e executado `benchmarks/run_bench.sh --default --abba --cooldown 1` (`single/`, `parallel/`, `runtime/`) contra o `HEAD` atual (`f9dcb247`), com `audit_perf_symbols.sh` **32/32 PASS**.
- **Single-thread vs. vanilla 4.2.0:** `linux-x64 eui` **-25.4%** (`1.38x` geomean, 30/31), `linux-x64 euc` **-35.1%** (`1.92x`, 28/30), `windows-x64 eui` **-22.1%** (`1.31x`, 31/31), `windows-x64 euc` **-35.3%** (`1.92x`, 30/31), `windows-x86 eui` **-28.6%** (`1.45x`, 31/31), `windows-x86 euc` **-35.2%** (`1.90x`, 29/31).
- **Correções observadas:** vanilla `linux-x64 euc` deu timeout (120s) em `05_st_cooperative_tasks.ex` (corrigido via `<ucontext.h>` fibers) e erro de checksum em `windows-x86 euc` `int_floor_div_and_bits` (`539049` vs. `47485`).
- Atualizada a seção `## Benchmarks` do `README.md` com os novos resultados de single-thread, destaques de `euc`, escalonamento multi-core (`PAR-01`) e primitivas de runtime (`RT-01`..`RT-05`).

---

## 2027-01-01

### Melhorias de Core do `UPSTREAM_FEEDBACK.md` (Tooling/LSP) + Correções Críticas no Windows
- **`[UP-IMP-001]` Diagnósticos estruturados em JSON Lines (`--json` / `EX_ERR_JSON=1`):** emitidos em `stderr` para erros de compilação (incluindo arquivo inexistente em `source/main.e`), warnings (`source/error.e`), erros de runtime interpretados com stack completa e `thread_id` (`source/be_rterror.c`) e executáveis traduzidos `euc` (`source/be_runtime.c`), preservando `ex.err` humano quando não suprimido.
- **`[UP-IMP-002]` Manifesto de runtime (`eui --dump-builtins` / `euc --dump-builtins`):** criado `source/dump_builtins.e` exportando JSON determinístico com `schema_version`, `version`, `tag`, `keywords`, `contextual_keywords` (`as`, `namespace`), `types`, `builtins` (com `kind`, `arity`, `min_args`, `max_args`, `default_arg_indices` de `source/keylist.e`) e `stdlib_concurrency` (de `include/euphoria/keywords.e`).
- **`[UP-IMP-004]` Modo binário portável em `std/io.e`:** adicionada `io:set_binary_mode(fn, binary = 1)` via opcode `M_SET_BINARY_MODE` (`359`), chamando `_setmode(_fileno(f), _O_BINARY/_O_TEXT)` no Windows e flush seguro em POSIX (verificado emitindo exatamente `b'X\nY'` sem `\r\n` no `STDOUT` do Windows x64).
- **`[UP-IMP-005]` Supressão de `ex.err` (`-test`, `-no-exerr` / `EX_NO_EXERR=1`):** `eui -test` não grava mais `ex.err` no `cwd`; adicionada flag `-no-exerr`/`--no-exerr` e env `EX_NO_EXERR=1` propagadas ao runtime C via `M_ERR_OPTIONS` (`360`).
- **`[UP-IMP-007]` CLI idempotente e `euc --help` limpo:** corrigidos `<0356>::`, `<0600>::`, descrição de `-lib-pic` e inclusão de `ARM64` em `source/traninit.e` + `source/msgtext.e`; corrigidos off-by-one em `find_next_opt()`/`validate_opt()` e adicionada deduplicação "última ocorrência vence" (`dedupe_last_wins()`) em `source/cominit.e` para flags escalares repetidas na CLI ou conflitantes com `eu.cfg`.
- **`[UP-IMP-008]` Caminhos relativos em `eu.cfg`:** `source/pathopen.e:load_euphoria_config()` agora resolve `-i`, `-eudir`, `-c`, `-lib` e `-lib-pic` relativos contra a pasta do próprio `eu.cfg` (e corrigido o typo `length(parm > 0)` → `length(parm) > 0`).
- **Correções bônus de bugs legados no Windows encontradas na validação:**
  - **`source/be_w.c`:** `show_console()` forçava `err_to_screen = TRUE` sem `EUCONS` e redirecionava `stderr` para `CONOUT$` mesmo em pipe, engolindo `puts(2, ...)` e erros de compilação no Windows — corrigido para detectar `GetConsoleScreenBufferInfo(STD_ERROR_HANDLE, ...)` e dar flush em `stderr`.
  - **`include/std/filesys.e`:** `canonical_path()` prefixava `:` em caminhos UNC do Windows (`\\wsl.localhost\...` → `:\\wsl.localhost\...`) quando `driveid(current_dir())` era vazio — corrigido para manter `lDrive = ""`.
- **Testes e validação:** criadas as suítes `tests/t_io_binary_mode.e` e `tests/t_cli_tooling.e`; validadas **100%** junto às regressões (`t_tokenize.e`, `t_syncolor.e`, `t_threads.e`) em **`linux-x64`** e **`windows-x64`**.
- **Documentação oficial (`docs/`) e comentários sincronizados:** atualizados `docs/using_euphoria.txt` (`--dump-builtins`, `--json`, `-no-exerr`, `EX_ERR_JSON`/`EX_NO_EXERR`, `-test` sem `ex.err`, flags escalares *last-wins*), `docs/e2c.txt` (`ARM64` em `-arch` e override sobre `eu.cfg`), `docs/installing.txt` (caminhos relativos em `eu.cfg`), docstring Creole de `std/io.e:set_binary_mode()` e comentários em `be_w.c`, `pathopen.e` e `cominit.e`.
- **Requisito de CRT no Windows documentado (`[UP-BUG-002]`):** documentado explicitamente em `docs/installing.txt` e `docs/e2c.txt` que o `bin/eu.a` pré-compilado (`windows-x64` / `windows-x86`) usa **`MSVCRT`** (não **`UCRT`**); registrada avaliação futura de migração/variante `UCRT` (`WIN-UCRT-1`) em `project_docs/ai/ROADMAP.json` e `[INS-075]`.

---

## 2026-12-29

### Modernização de `include/euphoria/*` (Opção A) e correção de `SIGSEGV` em `be_debug.c`
- **`include/euphoria/keywords.e` (Opção A):** adicionados os 4 builtins do compilador que faltavam (`find_from`, `match_from`, `profile`, `warning`) em `builtins` (espelhando `source/keylist.e`), e criadas as constantes separadas `thread_routines` (72 rotinas de `std/thread.e`, `std/try.e`, `std/parallel.e`, `std/process.e`) e `thread_constants` (22 constantes de `std/thread.e`, `std/try.e`, `std/process.e`).
- **`include/euphoria/tokenize.e`:** adicionados `T_THREAD_ROUTINE`/`T_THREAD_CONSTANT` (após `T_TEXT`, preservando enum legado) com opt-in `keep_thread_routines()`/`keep_thread_constants()` (default `FALSE`), `LAST_MULTI` movido para `state` (preservando `last_multiline_token()` sem argumentos), corrigidos `==` (antes `T_PLUS`), `scan_prefixed_number()` (validação por base + prefixos `'!'`/`'@'`/`'#'` para `convert:to_number`), notação científica com `string_numbers(1)`, `error_string()`, `hex_string()` (`%c`), `token_names` (`T_TEXT` + tokens thread), detecção de `"""` e reset de `SUBSCRIPT`/`INCLUDE_NEXT`/`Token` em `tokenize_string()`.
- **`include/euphoria/syncolor.e`:** corrigida alocação duplicada em `reset()`, removido `new()` solto no carregamento, corrigido uso de `BUILTIN_COLOR` para `T_BUILTIN`, adicionado `THREAD_COLOR` (acompanha `BUILTIN_COLOR` por padrão para manter `demo/eprint.ex` e `source/syncolor.e` seguros, sobrescrevível via `set_colors({{"THREAD", ...}})`) + `keep_thread_symbols()` (default `1`), `S_BRACKET_LEVEL` limitado a `>= 0` e variáveis de buffer tornadas locais de `SyntaxColor()`.
- **`include/euphoria/stddebug.e`:** incluídos `std/parallel.e`, `std/process.e`, `std/syncmap.e`, `std/thread.e` e `std/try.e`.
- **`include/euphoria/debug/debug.e` e `source/be_debug.c`:** adicionado `debug:thread_id()` (`M_THREAD_SELF` 304 sob `EU4_2`), corrigido loop de `get_parameter_syms()` (faltava avançar `next_sym`), adicionadas proteções contra ponteiro nulo/não inicializado e corrigido **bug real de `SIGSEGV`** em `be_debug.c:eu_call_stack()` quando chamado em worker threads (`while (stack_top > stack + 3)` + `if (new_pc == NULL) break;`).
- **Testes de regressão (`tests/t_tokenize.e`, `tests/t_syncolor.e`):** validados **100%** em `linux-x64` (`eui` + `euc`), `windows-x64` (`eui.exe -batch`) e **Raspberry Pi 4 (`aarch64` via `ssh nas`)** — no Pi 4, o `eui` pré-correção reproduziu `26/27` em `t_syncolor.e` e o `eui` recompilado passou `27/27`, com `euc` também 100% verde.
- **Comentários e docstrings sincronizados:** restaurado/atualizado o docstring de `last_multiline_token(state)` em `tokenize.e`, documentados `THREAD_COLOR`, `set_colors()`, `keep_thread_symbols()`, `keep_newlines()` e `reset()` em `syncolor.e`, atualizado cabeçalho de `keywords.e`, substituído TODO em `stddebug.e` e documentado o sentinela `NULL` em `be_debug.c:eu_call_stack()`.

---

## 2026-12-28

### Release `v4.2.0-threaded.11` (`dbe55e13`) + Refresh Bundle `eu-web v0.2.1`
- **Release `v4.2.0-threaded.11` (`dbe55e13`, run `52430829204`, 14/14 jobs verdes):** publicado com Pure + Bundle + `SHA256SUMS.txt` nos 6 alvos canônicos (`linux-x64/x86/arm64/arm`, `windows-x64/x86`) e notas de release resumidas no GitHub.
- **Fix 32-bit `EU4_2` (`dbe55e13`):** removido uso implícito de `bits_to_bytes()` em `source/scanner.e:1006` (`MAX_ATOM = float64_to_atom( {#FF, #FF, #FF, #FF, #FF, #FF, #EF, #7F} )`), corrigindo o build de `linux-x86`, `windows-x86` e `linux-arm` (que haviam falhado no run `52429750596`).
- **`eu-web v0.2.1` (commit `a124209`, CI `52432285486` verde, Release `52432488226` 7/7 verde):** atualizado `TEU_TAG` para `v4.2.0-threaded.11` após migração de `std/sync/map.e` → `std/syncmap.e`.
- **Bundle atualizado (`0b66eb16`, `refresh-bundle.yml` run `52432680411`, 8/8 jobs verdes, `1m32s`):** `bundle.json` e `README.md` atualizados para `eu-web v0.2.1`; `v4.2.0-threaded.11` inclui todas as 9 extensões oficiais (`json v0.1.3`, `sqlite v0.1.4`, `audio v0.1.2`, `eulibcurl v0.1.3`, `mqtt v0.1.3`, `lvgl v0.2.3`, `web v0.2.1`, `image v0.1.0`, `crypto v0.1.0`).

### Renomeação e Alinhamento de API: `std/sync/map.e` → `std/syncmap.e`
- **Movido e renomeado:** `include/std/sync/map.e` → `include/std/syncmap.e` (`namespace syncmap`), removendo o diretório vazio `include/std/sync/`.
- **API alinhada com `std/map.e` (conversão quase *drop-in* via `include std/syncmap.e as map`):**
  - Substituídos os nomes `smap_*` por `new(num_shards = 16)`, `put(m, key, val, op = PUT)`, `add(m, key, delta)`, `get(m, key, default_val = 0)`, `has(m, key)`, `remove(m, key)`, `clear(m)`, `size(m)`, `keys(m, sorted_result = 0)`, `values(m, key_list = 0, default_values = 0)`, `pairs(m, sorted_result = 0)` e `delete(m)`.
  - Adicionado enum público de operações (`PUT`, `ADD`, `SUBTRACT`, `MULTIPLY`, `DIVIDE`, `APPEND`, `CONCAT`, `LEAVE`) com liberação segura do mutex antes de `error:crash()` em operações inválidas.
- **Documentação e testes atualizados:** referência cruzada em `include/std/map.e`, `docs/THREADING.md`, `docs/manual.af` (`../include/std/syncmap.e`) e `tests/t_sync_map.e`.
- **Validação:** `eutest` em `tests/t_sync_map.e` (interpretado + traduzido) **2/2 (100%)**, Windows x64 `eui.exe -batch` **exit 0**, e teste de compatibilidade *drop-in* (`include std/syncmap.e as map`) **DROPIN_OK**.

### Novos Testes de Regressão, Limpeza de Órfãos e Ajuste ARM64
- **Novos testes adicionados:**
  - `tests/t_fenv.e`: suíte direta para `std/fenv.e` / `M_FENV` (`357`) (`clear`, `raise`, `test` com flags individuais `integer`, `sequence` `FE_ALL_EXCEPT` e limpeza seletiva).
  - `tests/t_literals.e`: checks de `scientific_to_float()` (`DOUBLE` 8B, `EXTENDED` 10B, `NATIVE`, `-0.0`, underscore e overflow).
  - `tests/t_serialize.e`: round-trip de floats não-diádicos (`0.01`, `0.02`, `0.1`, `3.14`, `PI`, `E`) e `0.01 != 0.02` (`F16B`/`F10B`).
  - `tests/t_int_opt_safety.e`: regressão 64-bit `0xffffffff + power(2,32)*0xffffffff = 18446744073709551615` (`log2ceil()`).
- **Ajuste ARM64 nos testes x87/x86-64 (padrão `t_c_singularity.e`):** adicionado `ifdef ARM64` em `t_c_overflow_sbni.e`, `t_c_overflow_shni.e`, `t_c_overflow_sdnf.e` e `t_c_slice_past_end_double.e` preservando integralmente o comportamento em x86/x64.
- **Limpeza local:** removidos 3 diretórios `.d` órfãos não rastreados (`t_c_deseq_func.d`, `t_c_fwd_dollar_length.d`, `t_fwd_enum_type.d`) e sobras de execução local em `tests/`.
- **Validação (sem nova tag):** **WSL `linux-x64` 12/12 (100%)**, **Raspberry Pi 4 `linux-arm64` 12/12 (100%)**, **Windows x64 8/8 (100%)**.

### Modernização e Correções em `include/std/net/*` + `M_SOCK_GETADDRINFO` (`INS-072`)
- **`source/be_socket.c`, `source/be_socket.h`, `source/be_machine.c`, `source/execute.h`:**
  - Adicionado `M_SOCK_GETADDRINFO` (`358`) com `eusock_getaddrinfo()`, thread-safe e com suporte dual-stack IPv4/IPv6 via `getaddrinfo()` / `inet_ntop()`.
  - No Windows (`_WIN32`), `getaddrinfo`, `freeaddrinfo` e `inet_ntop` são carregados dinamicamente via `GetProcAddress(ws2_32.dll, ...)` dentro de `eusock_wsastart()`, preservando binários `-static` sem `-lws2_32`.
- **`include/std/net/dns.e`:**
  - Removido código morto comentado de 32 bits (`peek4u`), adicionadas `getaddrinfo()` e `resolve()` (IPv4+IPv6, thread-safe), e revisada toda a documentação eudoc.
- **`include/std/net/common.e`:**
  - Adicionadas `is_ipv4()`, `is_ipv6()` e `join_host_port()`; `is_inetaddr()` e `parse_ip_address()` agora suportam IPv6 (`::1`, `2001:db8::1`, `[::1]:8080`, `::ffff:192.0.2.1`). Corrigido aviso `builtin_chosen` com `eu:find()`.
- **`include/std/net/url.e`:**
  - Corrigidos bugs de *out-of-bounds* em URLs curtas, tratamento de `#fragment`, autoridade com IPv6 `[host]` e `:`/`@` na query string, `parse_querystring()` seguro (chaves sem `=`, `=` em valores, `%` truncado), `encode()` conforme RFC 3986 (`-._~` e typo `alphanum` removido) e `decode()` seguro contra `%XX` inválido.
- **`include/std/net/socket.e`:**
  - Adicionados helpers em Euphoria puro: `send_all()`, `recv_exact()` e `recv_until()`.
- **`include/std/net/http.e`:**
  - Adicionado aviso explícito no topo e na documentação das rotinas recomendando **`EULibCurl`** (`https://github.com/xfox26/EULibCurl`, incluído no *Bundle*) para código de produção e HTTP/HTTPS/HTTP2 real.
  - Migrado para `std/net/socket.e`, corrigidos proxy (`conn_port`), decodificação RFC 9112 *chunked* hexadecimal condicional, `redirect_url()`, inicialização de `content_1` em `http_get()`, Basic Auth a partir da URL, headers sem espaço após `:` e loop com `send_all()`.
- **Validação:**
  - `linux-x64` (`library`, `backend`, `interpreter`): `t_net_common.e`, `t_net_url.e`, `t_net_dns.e`, `t_net_socket.e` **4/4 (zero warnings)** + teste loopback HTTP/1.1 (`GET` `Content-Length`, `GET` *chunked* hex, `302` redirect relativo, Basic Auth, `POST` `Content-Length`) **6/6 requisições OK**.
  - `windows-x64` (`library`, `interpreter` sem `-lws2_32`): `t_net_common.e`, `t_net_url.e`, `t_net_socket.e` **PASS** e probe `dns:getaddrinfo("localhost", 80)` / `dns:resolve("localhost")` retornando IPv6 `::1` + IPv4 `127.0.0.1` (`EXIT=0`).

### Correções `M_PARSE_SCINOT`, `M_FENV`, `log2ceil` 64-bit, `serialize.e F16B` e Testes Legados (`INS-071`)
- **`M_PARSE_SCINOT` (`356`) em C (`source/execute.h`, `source/be_machine.c`, `source/scanner.e`, `include/std/get.e`, `include/std/scinot.e`):**
  - Parser de notação científica em C via `strtold()` (`__mingw_strtold()` no MinGW-w64) / `strtod()`, com classificação IEEE bit-a-bit (imune a `-ffast-math` / `-ffinite-math-only`) e `feraiseexcept(FE_OVERFLOW|FE_UNDERFLOW)`.
  - `scanner.e` e `std/get.e` usam `machine_func(356, ...)` diretamente sob `EU4_2` (reduzindo binários em ~35 KB por não incluir mais `scinot.e`).
  - `std/scinot.e` foi **mantida sem `@deprecated@`** como wrapper transparente: tanto `scientific_to_atom()` quanto `scientific_to_float()` delegam para `M_PARSE_SCINOT` (+ `atom_to_float64`/`atom_to_float80`) sob `EU4_2`, mantendo fallback Euphoria para o bootstrap 4.1.0.
- **`M_FENV` (`357`) nativo em C (`source/execute.h`, `source/be_machine.c`, `include/std/fenv.e`):**
  - Substituído o carregamento via `open_dll()` (que continha typo `"mscrv120.dll"` e falhava no Windows; `ucrtbase.dll` não exporta `feraiseexcept` e retorna flags incompatíveis em `fetestexcept`) por chamada direta ao `<fenv.h>` do runtime C com bitmask normalizado (`1=INVALID, 2=DIVBYZERO, 4=OVERFLOW, 8=UNDERFLOW, 16=INEXACT`). Corrige **todas as 10 falhas** `t_c_overflow_*` / `t_c_underflow_*` no Windows. Fallback 4.1.0 também atualizado para `"msvcr120.dll", "ucrtbase.dll"`.
- **`source/compile.e` (`log2ceil()` e aritmética de intervalo 64-bit):** substituído `int_to_bits()` (32-bit, truncava `2^32` → `MININT`) e corrigidos `range_lap64` (`*` → `+`) e testes de mesmo sinal (`range_a[1] * range_a[2] > 0`). Corrige `0xffffffff + power(2,32)*0xffffffff` retornando `-1` no `euc` (`linux-x64` e `linux-arm64`).
- **`include/std/serialize.e` (`F16B = 2`):** serializa `binary128` via `M_A_TO_F128` (`354`) em `ARM64 and EU4_2` e decodifica `F16B` via `M_F128_TO_A` (`355`) em todas as plataformas (compatível com leitura de `F10B`), corrigindo `t_map.e` em `linux-arm64`.
- **Testes legados:**
  - `tests/t_c_singularity.e:20`: incluídas `"ucrtbase.dll", "msvcrt.dll"` antes de `"crtdll.dll"` (corrige falha no Windows 64-bit).
  - Removidos `tests/t_c_integer_destroys.e` e `tests/t_c_integer_destroys.d/control.err` (obsoletos após commit upstream `793ba705` / *ticket 937*, substituídos por `t_937.e` e `t_autoclose.e`).
- **Validação (sem nova tag):**
  - Recompilados `eubin` (bootstrap 4.1.0), `linux-x64`, `linux-arm64` e `windows-x64`.
  - Testes direcionados finais (incluindo todos os fixes + regressão): **WSL `linux-x64` 24/24 (100%)**, **Raspberry Pi 4 `linux-arm64` 19/19 (100%)**, **Windows x64 `eui.exe` 18/18 (100%)** + probe `fenv` validado.
  - Suítes completas anteriores (antes do fix final de `fenv`/`singularity`/`integer_destroys`): WSL `339/350` (97%), Pi `eui` `194/208` (93%) e `euc` shards `329/350` (94%), Windows `eui.exe` `188/208` (90%).

### Correção Crítica `linux-arm64` (`INS-070`): `F16B` (`binary128`), `float80`, `LONG64`, `EARM64`, `euc -dll` e `std/fenv.e`
- **Causa raiz confirmada no Raspberry Pi 4 (`aarch64`, `sizeof(long double) = 16`, `LDBL_MANT_DIG = 113`):**
  - `compress.e` serializava literais não-`float64`-exatos com `F10B` (`atom_to_float80`), copiando apenas os 10 bytes de mantissa; `be_decompress.c` e `be_machine.c:float_to_atom()` liam bytes não inicializados/fora dos limites da union.
  - Afetava **não apenas `eui`**, mas também **notação científica no `euc`** (`scanner.e:1219` → `std/scinot.e:596` → `float80_to_atom()`, quebrando até `std/unittest.e` `1e-9`/`1e-12`), `std/serialize.e`, `std/convert.e`, `std/scinot.e` e `eub`/`eubind`/`eushroud`/`eudis`.
- **Correções aplicadas:**
  - **`source/be_float_conv.h` (novo):** conversões bit-a-bit portáteis `x87 float80 ↔ IEEE binary128 ↔ double` (fast path `memcpy` preservado quando `LDBL_MANT_DIG == 64`).
  - **`source/compress.e`, `source/be_decompress.c`, `source/be_machine.c`, `source/execute.h`:** nova tag `F16B = 246` com ajuste `CACHE0 = 181` / `MAX1B = 243` e `IL_VERSION = 14` (evita colisão com slot 64 do cache), opcodes internos `M_A_TO_F128` (`354`) / `M_F128_TO_A` (`355`), `F16B` lossless em `ARM64`, e `float_to_atom`/`atom_to_float80` seguros em todas as arquiteturas.
  - **`source/emit.e` (`1218, 1227, 1332`):** incluído `IARM64 or TARM64` para que `poke_long`/`peek_longs`/`peek_longu` sejam 64-bit em `linux-arm64`.
  - **`source/be_execute.c`, `source/be_runtime.c`, `source/compile.e`:** estendidos guards `#if defined(EARM)` para `EARM64` (e `defined(__aarch64__) || defined(__arm__)` em `compile.e`, pois `euc` não passa `-DEARM64` ao compilar código de usuário) corrigindo casts float negativo → unsigned int (`fcvtzu` satura em `0`) em `poke*` e `D*_bits`.
  - **`source/traninit.e:279`:** adicionado `or TARM64` na seleção de `user_pic_library` (`euc -dll`).
  - **`include/std/fenv.e:6,17`:** priorizado `"libm.so.6"` antes de `"libm.so"` (linker script no Debian) e corrigido typo `"uozev"` → `"uozei"`.
  - **Testes:** adicionado suporte `ARM64` em `tests/t_ifdef.e`, `tests/t_machine_info.e` e `tests/t_dep.e` (shellcode AArch64 `scvtf`/`fmul`/`ret`, 12 bytes).
- **Validação (hardware real Raspberry Pi 4 + Host):**
  - Recompilados `eubin`, `linux-arm64`, `linux-x64` e `windows-x64`.
  - Pi 4 (`aarch64`): `repro_fp2.ex` 100% exato em `eui`, `euc` e `eubind+eub` (`100 x os:sleep(0.01) = 1.010s`); demo `mdns-discovery` iniciou e permaneceu ouvindo queries mDNS reais; `euc -dll` (`libtest_arm64.so`) carregou via `open_dll()` retornando `3.02`; suíte `eui` completa subiu de **77% → 90%** (48 → 21 falhas); suíte `euc` direcionada subiu de **5/20 → 18/20** (`t_machine.e` `RC=0`, `t_memory.e` `poke_long`/`peek_longu` corrigidos, 15/15 threads+FFI OK).
  - Host `linux-x64`: `eutest` **25/26** (única falha: `euc t_memory.e` pré-existente).
  - `windows-x64`: `eui.exe -batch` **10/11** (`t_dep.e` por path UNC `dep3.e`).
- **Achados pré-existentes registrados (fora do escopo):** `0xffffffff + power(2,32)*0xffffffff = -1` no `euc` em `x64` e `arm64`; `t_map.e` em `binary128` (`1e100+999e90` vs `scinot.e` 64-bit e `SM_RAW` via `atom_to_float80`).

## 2026-12-27

### Refresh do Bundle `v4.2.0-threaded.10` — Inclusão de `eu-crypto v0.1.0` (9 Extensões Oficiais!)
- Habilitado **`eu-crypto v0.1.0`** (`xfox26/eu-crypto`, `libsodium` estática em `debian:bookworm`, 6 arquiteturas + `SHA256SUMS.txt`) em `bundle.json` (totalizando **9 extensões oficiais**: `json`, `sqlite`, `audio`, `eulibcurl`, `mqtt`, `lvgl`, `esp`, `image`, `crypto`).
- Concluído **`refresh-bundle.yml`** (`run 52182929090`, **8/8 jobs verdes**, 1m37s) sobre `v4.2.0-threaded.10` (sem nova tag). Validado Bundle `linux-x64`: `SHA256SUMS.txt` OK, `LICENSE` preservado, `THIRD_PARTY_NOTICES.txt` com as 9 extensões, `libeucrypto.so` e `libeuimage.so` em **`GLIBC_2.34`**, smoke test zero-config (`SHA256_EMPTY` exato + `IMG_OK=1 W=4 H=4`).

## 2026-12-26

### Preparação da Release `v4.2.0-threaded.10` (`std/net/socket.e`, `RISK-064`, `glibc <= 2.34`)
- Adicionada seção `## [v4.2.0-threaded.10] - 2026-12-26` em `CHANGELOG.md` cobrindo `std/net/socket.e` (`946f8064`), `RISK-064` (`9d761a6c`), guia GCC/MinGW-w64 (`2af98bae`), `refresh-bundle.yml` (`e268e9cf`) e Bundle `glibc <= 2.34` (`e583d198`).
- Publicada e enviada a tag **`v4.2.0-threaded.10`** (`6a50271d`, `run 52043634489` **14/14 verde**, marcada como `Latest`).
- Atualizado `TEU_TAG` no `eu-esp` para `v4.2.0-threaded.10` (`9619bc7`, CI `52045100212` verde em Linux e Windows x64), publicada tag **`eu-esp v0.1.2`** (`run 52045252856`, `mdns.e` + `mdns-discovery` + `std/net/socket.e`), atualizado `bundle.json` → `esp: v0.1.2` e concluído **`refresh-bundle.yml`** (`run 52045381595`, **8/8 jobs verdes**).

### Correção `[RISK-064]` (`INS-069`) — `std/net/socket.e` sem `sockaddr_in` no heap nem `delete_routine`
- **Auditoria (`source/be_thread.c:66-153`):** `eu_msg_pack_node()`/`eu_msg_unpack_node()` não copiam `cleanup` (`delete_routine`), portanto não havia *double-free*; porém, o ponteiro bruto `sockaddr_in_ptr` copiado entre threads criava risco real de **use-after-free** e corrida em `connect()`/`bind()`.
- **Correção da causa raiz (`source/execute.h`, `source/be_socket.h`, `source/be_socket.c`, `source/be_machine.c`, `include/std/net/socket.e`):** adicionados `M_SOCK_SOCKET_NOSTRUCT` (`351`), `M_SOCK_CONNECT_STACK` (`352`) e `M_SOCK_BIND_STACK` (`353`) usando `struct sockaddr_in` local na stack (sem `EMalloc`/`delete_routine` e sem o leak de `address` em `INADDR_NONE`). Handles de `std/net/socket.e` agora são `{ fd, 0 }`. `std/socket.e` legado permaneceu intacto.
- **Testes & Validação (`tests/t_net_socket.e`):** recompilados `linux-x64` (`eu.a`, `euso.a`, `eui`), `windows-x64` (`eu.a`, `eui.exe`, `euiw.exe`) e `windows-x86` (`eu.a`). `t_net_socket.e` passou em Linux `eui` (**32/32**), Linux `euc` (**32/32**), Windows x64 `eui.exe -batch` (`EXIT=0`) e `t_net_socket_w64.exe -batch` cross-traduzido (`EXIT=0`); legado `t_socket.e` passou em Linux `eui` (**27/27**) e Windows x64 `eui.exe -batch` (`EXIT=0`).

### Novo `include/std/net/socket.e` (Multicast IPv4 + `local_address()`) e deprecação de `std/socket.e` (`INS-068`)
- **Compatibilidade legada preservada:** `include/std/socket.e` (`namespace sockets`) foi mantido intacto em comportamento e marcado como `@deprecated@` no cabeçalho (indicando migração para `std/net/socket.e`).
- **Novo módulo moderno `include/std/net/socket.e` (`namespace socket`):** agnóstico a threads e *thread-safe*, com API familiar ao `std/socket.e` antigo:
  - Constantes IPv4 multicast via backend C (`ESOCK_TYPE_IP_OPTION = 4`): `IPPROTO_IP`, `IP_ADD_MEMBERSHIP`, `IP_DROP_MEMBERSHIP`, `IP_MULTICAST_TTL`, `IP_MULTICAST_LOOP`, `IP_MULTICAST_IF`.
  - Helpers cross-platform (retornam `OK = 0` ou erro negativo): `join_multicast_group()`, `leave_multicast_group()`, `set_multicast_ttl()`, `set_multicast_loop()`.
  - `local_address(sock)` (`getsockname()` → `{ip_string, port}` em *host byte order*).
  - Correções no módulo novo: `set_option()` retorna `OK` (`0`) em sucesso (em vez de `optval`) e `receive_from()` retorna `client_port` em *host byte order* (`ntohs`).
- **Backend C (`source/execute.h`, `source/be_socket.h`, `source/be_socket.c`, `source/be_machine.c`):** adicionados opcodes `348..350` (`M_SOCK_GETSOCKNAME`, `M_SOCK_MULTICAST_GROUP`, `M_SOCK_RECVFROM_HBO`), carregamento dinâmico de `getsockname` em `ws2_32.dll`, `#include <ws2tcpip.h>` incondicional no `_WIN32` e `#include <string.h>` para `memset`.
- **Documentação & Testes:** adicionado `../include/std/net/socket.e` em `docs/manual.af` e criada suíte `tests/t_net_socket.e`.
- **Validação:** recompilados `linux-x64` (`eu.a`, `euso.a`, `eui`), `windows-x64` (`eu.a`, `eui.exe`, `euiw.exe`) e `windows-x86` (`eu.a`). `t_net_socket.e` passou em Linux `eui` (**29/29**), Linux `euc` (**29/29**), Windows x64 `eui.exe -batch` (`EXIT=0`) e `t_net_socket_w64.exe -batch` cross-traduzido (`EXIT=0`); legado `t_socket.e` passou em Linux `eui` (**27/27**) e Windows x64 `eui.exe -batch` (`EXIT=0`).

### Refresh dos Assets do Bundle `v4.2.0-threaded.9` (Extensões `glibc <= 2.36`)
- Sem nova tag e sem alterar o runtime/build `linux-arm` do `threaded_euphoria`:
  - `eu-sqlite`: `v0.1.3` → **`v0.1.4`** (`debian:bookworm`, corrige `GLIBC_2.43` em `x86` e `2.38` nos demais Linux)
  - `EULibCurl`: `v0.1.2` → **`v0.1.3`** (`debian:bookworm`, corrige `GLIBC_2.38` em todos os Linux)
  - `paho.mqtt.euphoria`: `v0.1.2` → **`v0.1.3`** (`debian:bookworm`, corrige `GLIBC_2.38` em todos os Linux)
  - `eu-lvgl`: `v0.2.2` → **`v0.2.3`** (`debian:bookworm`, corrige `GLIBC_2.43` em `x64` e `2.38` em `arm64`)
  - Mantidos `eu-json v0.1.3` (`GLIBC <= 2.17`), `eu-audio v0.1.2` (`GLIBC <= 2.34`) e `eu-esp v0.1.1` (puro Euphoria).
- Executado o workflow `refresh-bundle.yml` (`run 51995707373`, **8/8 jobs verdes**) para atualizar os 6 pacotes Bundle e `SHA256SUMS.txt` da release `v4.2.0-threaded.9`. Auditoria final `readelf --version-info`: **24/24 `.so` em todas as 4 arquiteturas Linux agora em `<= GLIBC_2.34`** (`SHA256SUMS.txt` OK).

### Documentação — Guia de instalação GCC / MinGW-w64 para `euc` (sem nova tag)
- **`README.md`, `docs/installing.txt`, `docs/THREADING.md` e `project_docs/human/BUILD_GUIDE.md`:** adicionadas instruções didáticas por plataforma para instalar o compilador C necessário ao `euc` (**MinGW-w64 GCC 14 `msvcrt`** via WinLibs/MSYS2 no Windows, `PATH`, `-batch`, `-gcc`; e GCC via `apt`/`dnf`/`pacman` no Linux).
- **Remoção explícita de suporte legado:** documentado claramente que **Open Watcom**, **DOS** e **Windows 95/98/ME** não são mais suportados — o padrão do Threaded Euphoria é **GCC / MinGW-w64**.

### Correção `[BUG-016]` / `[RISK-063]` (`INS-067`) — Truncamento `LLP64` em `get_pos_int()` no Windows x64 (Sem Nova Tag)
- **`source/be_machine.c:232-246`:** `uintptr_t get_pos_int()` convertia `DBL_PTR(x)->dbl` para `(unsigned long)` (**32-bit no Windows x64 `LLP64`**), truncando todo ponteiro 64-bit encaixotado em `d_ptr` — como qualquer ponteiro vindo de `allocate(n, 1)`/`allocate_string(s, 1)`/`delete_routine(ptr, ...)` (enquanto `free()` manual recebia `ATOM_INT` 64-bit e funcionava). Alterado para `(d < 0.0) ? (uintptr_t)(intptr_t)d : (uintptr_t)d`. Bug **100% upstream** (já presente em `fdac8fd9`).
- **Testes:** removida a guarda `ifdef UNIX` em torno de `filesys:move_file` em `tests/t_int_opt_safety.e` e adicionada a seção 13 (`allocate_string(..., 1)`).
- **Validação:** Windows x64 `eui.exe -batch` (`repro16.ex`, `repro16_c.ex`, `repro16_check.ex`, `win_mf/t.ex`, `t_int_opt_safety.e` `EXIT=0`, `t_threads.e` `EXIT=0`, `t_filesys.e` sem crash — apenas asserções UNC WSL2), `t_ios_w64.exe` cross-traduzido (`EXIT=0`) e `eutest` Linux **8/8 (100%)**. Impacto de performance nulo.

### Correções `[BUG-014]` (`INS-065`) e `[BUG-015]` (`INS-066`) — Sem Nova Tag
- **`[BUG-014]` (`source/compile.e`):** corrigidos 7 pontos (`unary_div`, `unary_optimize`, `opRHS_SUBS`, `opPLUS1`) que passavam `HasDelete(dest)` (flag antigo do destino sobrescrito, frequentemente `1` por `opC_FUNC` propagar `GDelete()`) para `SetBBType()`. Isso fazia `SetBBType()` promover `TYPE_INTEGER` → `TYPE_DOUBLE` e `opNOT_IFW()` emitir `DBL_PTR(x)->dbl != 0.0` sem guarda `IS_ATOM_INT` (causando segfault em `filesys:move_file(src, dest, 1)` no `euc`). Adicionada seção 12 em `tests/t_int_opt_safety.e` (`move_file` sob `ifdef UNIX` até a correção do `[BUG-016]`/`[RISK-063]` pré-existente no Windows x64).
- **`[BUG-015]` (`source/be_execute.c`, `source/be_runtime.c`, `source/be_thread.c`):**
  1. `eu_interp_cleanup_worker()` reestruturado em teardown reverso de 4 fases (`M_NORMAL` heap → `M_TEMP` → `M_CONSTANT` → liberação de `saved_privates`/`u.subp.code`/`fe.st`), mantendo literais `M_CONSTANT`, globais `ATOM_INT` e bytecode vivos durante `delete_routine`.
  2. `udt_clean()` agora protege a leitura de `prev_frame` (`EU_EXPR_STACK != NULL && EU_EXPR_TOP > EU_EXPR_STACK`), evitando under-read em `EU_EXPR_STACK[-1]` após `eu_interp_run_worker()`.
  3. `eu_tls_cleanup_array()` e `eu_tls_cleanup_slots()` (no `euc`, descoberto pelo novo teste de regressão!) reestruturados em 2 fases reversas usando `eu_obj_has_direct_cleanup()` (com guarda `NOVALUE`/`IS_ATOM_INT`), evitando zerar handles `double` (como `shared_create`) antes de rodar destrutores.
  4. Adicionada seção 9 em `tests/t_threads.e`.
- **Descoberta adicional (`[BUG-016]` / `[RISK-063]`):** reproduzido no Windows x64 tanto em `eui.exe` quanto em `t_ios_w64.exe` (até em `move_file("a.tmp", "b.tmp", 0)` → `signal 11` em `std/machine.e:2354`).
- **Validação:** `eutest` Linux **100%** (incluindo `t_threads`, `t_int_opt_safety`, `t_filesys`, `t_937`, `t_autoclose`, `t_delete`, `t_tasks`, `t_channels`, `t_shared`, `t_mutex`, `t_mailbox`, `t_thread_errors`, `t_thread_tasks`, `t_thread_ffi`, `t_foreign_callback`, `t_try`, `t_multiassign`), `t_threads.e -debug` PASS, `make test-asan` **4/4**, `make test-tsan` **4/4**, `eu-esp tests/test_server.ex` (workaround `ESP_DEV` removido) **3/3 `EXIT=0`**, e Windows x64 `eui.exe -batch` + `t_threads_w64.exe` + `t_ios_w64.exe` **PASS**. Nenhuma tag nova publicada.

---

## 2026-12-26

### Preparação da Release `v4.2.0-threaded.9` (7 Extensões com `eu-esp v0.1.0` + `BUG-014..016`)
- **`eu-esp v0.1.0`** corrigido para o layout canônico do Bundle (`include/ext/esp/`, `THIRD_PARTY_NOTICES.txt`, rewrite `include esp/` → `include ext/esp/`) e habilitado em `bundle.json` (`"enabled": true`).
- **Proteção em `.github/workflows/euphoria.yml`:** `assemble-bundle` remove qualquer `LICENSE` da raiz do pacote de extensão antes de mesclar no Bundle.
- Adicionada seção `## [v4.2.0-threaded.9] - 2026-12-26` em `CHANGELOG.md` e enviada tag **`v4.2.0-threaded.9`**.
- **Release `v4.2.0-threaded.9` publicada e marcada como `Latest`:** commit `1f78904e`, `run 51898713474` (**14/14 jobs verdes**), CI `51898710145` verde, CodeQL `51898710099` verde, **13 assets** (6 Pure + 6 Bundle com **7 extensões** incl. `eu-esp v0.1.0` + `SHA256SUMS.txt`). Bundle `linux-x64` validado localmente (`SHA256 OK`, `LICENSE` preservado, `THIRD_PARTY_NOTICES.txt` com `esp (v0.1.0)`, `include/ext/esp/`, `docs/ext/esp/architecture.html` e import zero-config `ESP_BUNDLE_OK=2`).

### Sincronização de `build_bundle_docs.py` (`ARCHITECTURE.md`) & Registro de `eu-esp` em `bundle.json`
- **`tools/build_bundle_docs.py`:** sincronizado com `/home/doug/eu-ecosystem/build_bundle_docs.py` (`c01acc9`) — adiciona suporte opcional a `ARCHITECTURE.md` → `architecture.html`, coluna `Architecture` em `docs/ext/{INDEX.md,index.html}` e navegação `ext_nav` condicional (evita links quebrados quando `API.md`, `THREADING.md` ou `ARCHITECTURE.md` não existem). Testado localmente com cenário misto (`esp` com `ARCHITECTURE.md` + `json` sem `ARCHITECTURE.md`).
- **`bundle.json`:** `eu-esp` (`xfox26/eu-esp`) registrado com **`"enabled": false`** (`tag: "v0.1.0"`). Verificação identificou que o repositório ainda não possui tags/GitHub Release, não tem workflow de empacotamento 6-arch + `SHA256SUMS.txt` e ainda não segue o layout do Bundle (`include/ext/esp/`, `docs/ext/esp/`, `demo/ext/esp/`). Assim que publicar o release canônico, basta mudar `"enabled": true`.

## 2026-12-25

### Preparação da Release `v4.2.0-threaded.8` (6 Extensões + `eu-lvgl v0.2.2`)
- Atualizado `bundle.json` para as últimas tags publicadas das 6 extensões oficiais (todas verificadas com 6 arquiteturas em `SHA256SUMS.txt`):
  - `eu-json`: `v0.1.2` → **`v0.1.3`**
  - `eu-sqlite`: `v0.1.2` → **`v0.1.3`**
  - `eu-audio`: `v0.1.1` → **`v0.1.2`**
  - `EULibCurl`: `v0.1.1` → **`v0.1.2`**
  - `paho.mqtt.euphoria`: `v0.1.1` → **`v0.1.2`**
  - `eu-lvgl`: `v0.2.1` → **`v0.2.2`** *(primeira release oficial do Bundle com `eu-lvgl`)*
- Adicionada seção `## [v4.2.0-threaded.8] - 2026-12-25` em `CHANGELOG.md` resumindo otimizações (`INS-059`..`INS-064`), tag Git nos banners `-v`, unificação de `benchmarks/`, limpeza de legados Watcom/DOS e o novo Bundle de 6 extensões.
- Publicada e enviada a tag **`v4.2.0-threaded.8`** para acionar o workflow de release 6-arch no GitHub Actions.
- **Fix de CI da release (`v4.2.0-threaded.8`):** atualizado `../License.txt` → `../LICENSE` em `docs/manual.af` e `$(TRUNKDIR)/LICENSE` em `source/Makefile.gnu` (`run 51843896491`); como o `eudoc.ex` exige extensão `.txt` (`run 51844453312`: `Unknown file type '../LICENSE'`), o texto da licença foi incorporado em `docs/licensing.txt` (bloco `{{{...}}}`) e a linha `../LICENSE <nowiki` removida de `docs/manual.af`. Tag `v4.2.0-threaded.8` movida para o novo commit.
- **Release `v4.2.0-threaded.8` publicada e marcada como `Latest`:** commit `239cd2b5`, `run 51844639246` (**14/14 jobs verdes**), CI `51844636258` verde, CodeQL `51844635199` verde, **13 assets** (6 Pure + 6 Bundle com as 6 extensões oficiais + `SHA256SUMS.txt`), publicada em `2026-12-25T20:49:52Z`.

### Fast-path Inline de Retorno Recursivo no `eui` (Nível 1) & Nota para Estudo Futuro (Nível 3, `INS-064`)
- **`source/be_execute.c` (`L_RETURNF`/`L_RETURNP`):** fast-path inline LIFO quando `top == sub` e o topo de `saved_privates` pertence à `EU_CURRENT_TASK`, evitando zerar `resident_task = -1` e eliminando chamadas frias a `restore_privates()` (devolvendo o bloco direto para `_eu_tls->f_pb_free[pb_sz]`).
- **Resultados (`recursion_tak_18_12_6`, `eui`, ABBA vs `t.7`, `chk=84`):**
  - `linux-x64`: `51.8 ms` → **`45.0–47.2 ms`** (`min 45.0 ms`, supera `v4.1.0` `46.30 ms`).
  - `windows-x64`: `55.4 ms` → **`47.5–52.1 ms`** (`min 47.3 ms`, supera `v4.1.0` `50.74 ms`).
  - `windows-x86`: `59.8 ms` → **`50.5 ms`** (`min 49.2 ms` em R1; R2 teve spike de `86.4 ms`).
- **Estudo futuro registrado (`VM-L3-1`):** reescrita arquitetural do interpretador `eui` para *stack frames* indexados por `fp[offset]` (Nível 3) adicionada em `project_docs/ai/ROADMAP.json` e `benchmarks/BENCHMARK_NOTES.md` (Seção 13).
- **Validação:** rebuilds `linux-x64`, `windows-x64` e `windows-x86`; `audit_perf_symbols.sh` **32/32 PASS**; Win64/Win86 `eui.exe -batch` **6/6 PASS**; `eutest` Linux **8/8 (100%)**.

### Correções P2 de Performance: `Concat()` com `EXTRA_EXPAND` & Free-list `private_block` (`INS-063`)
- **`source/be_runtime.c` (`Concat`):** crescimento amortizado in-place via `EXTRA_EXPAND` + `ERealloc` + `postfill` quando `a_obj == *target && a_obj != b_obj && a->ref == 1` (fallback seguro para `s &= s` e `MAX_SEQ_LEN/2`).
- **`source/be_tls.h` + `source/be_execute.c`:** cache *free-list* per-thread `f_pb_free[17]` em `eu_rt_tls_t` para `save_private_block()` / `load_private_block()` (passando `tls` por parâmetro), limpeza no teardown de workers e `restore_privates()` marcado `noinline, cold` (`do_exec` mantido em **`1`** load TEB em Win64/Win86).
- **Resultados `string_concat_append_120x` (6/6 acima de `v4.1.0` e `t.7`, `chk=2708000`):**
  - `linux-x64`: `euc` **`5.7 ms`** (`−21.3%` vs `t.7`, `−8.1%` vs `4.1.0`) | `eui` **`10.1 ms`** (`−13.6%` / `−20.3%`)
  - `windows-x64`: `euc` **`9.3 ms`** (`−21.6%` / `−15.3%`) | `eui` **`12.0 ms`** (`−19.0%` / `−13.7%`)
  - `windows-x86`: `euc` **`10.4 ms`** (`−21.3%` / `−25.8%`) | `eui` **`11.9 ms`** (`−25.8%` / `−9.6%`)
- **Validação:** rebuild limpo (`back/*.o`) em `linux-x64`, `windows-x64` e `windows-x86`; `audit_perf_symbols.sh` **32/32 PASS**; `test_concat.ex` (`eui` + `euc`); `eutest` Linux **8/8 (100%)**; Win64 & Win86 `eui.exe -batch` **8/8 PASS**.

### Correções P1 de Performance: `RHS_Slice`, `EMalloc`/`EFree` e Retorno no Interpretador (`INS-062`)
- **`source/be_alloc.c`:** `eu_alloc_thread_init()` marcado como `noinline, cold` (`EFree` TEB loads `2 → 1`; hot path de `EMalloc` = `1`).
- **`source/be_runtime.c` (`RHS_Slice`):** `rhs_slice_target` cacheado em variável local (`5 → 1` load TEB em Win86/Win64) + *unroll* 4× do loop de cópia.
- **`source/be_execute.c` (`L_RETURNF`/`L_RETURNP`):** guard inline `resident_task != EU_CURRENT_TASK` antes de chamar `restore_privates()`.
- **Resultados (`euc`):**
  - `aliased_rhs_slice_cow`: Win86 `43.42 → 39.5 ms` (**`−9.0%`**, `−8.2%` vs `t.7`); Win64 `33.19 → 30.9 ms` (**`−6.9%`**, **`−10.6%` vs `v4.1.0`**).
  - `seq_alloc_append_nested`: Win86 `26.15 → 23.5 ms` (**`−10.1%`**); Win64 `17.24 → 16.6 ms` (`−8.7%` vs `t.7`).
  - `empty_call_frame_overhead`: Win86 `12.18 → 11.3 ms` (**`−7.2%`**); Win64 `16.84 → 16.0 ms` (`−5.0%` vs `t.7`).
- **Validação:** rebuilds `linux-x64`, `windows-x64` e `windows-x86`; `audit_perf_symbols.sh` **32/32 PASS**; `eutest` Linux **8/8 (100%)**; Win64 & Win86 `eui.exe -batch` **8/8 PASS**.

### Correções P0 de Performance: `opFLOOR_DIV` Inteiro Exato & `find_from` 4× Unroll (`INS-061`)
- **`source/compile.e` (`opFLOOR_DIV`):** substituído o `EUFLOOR((eudouble)a / (eudouble)b)` (x87 80-bit) por divisão inteira exata sem overflow (`((a + 1) / b) - 1` para `b > 0, a < 0`; `((a - 1) / b) - 1` para `b < 0, a > 0`; `NewDouble(-(eudouble)MININT)` preservado para `MININT / -1`).
- **`source/be_runtime.c` (`find_from`):** adicionado `__attribute__((aligned(32)))` e caminho rápido inteiro com *unroll* 4× (com fallback exato para `NOVALUE`, sequências e `INT-DBL`).
- **Resultados (vs `v4.2.0-threaded.7`, checksums idênticos):**
  - `int_floor_div_and_bits` (`euc`): Linux `16.3 → 2.9 ms` (**5.62×**), Win64 **`3.9 ms`**, Win86 **`3.4 ms`**.
  - `find_from_int_scan` (`euc`): Linux `123.0 → 64.2 ms` (**1.92×**), Win64 `137.28 → 69.2 ms` (**1.98×**), Win86 `149.61 → 74.6 ms` (**2.01×**).
  - `sieve8k_cow_find` (`euc`): Linux `73.5 → 49.2 ms` (**1.49×**), Win64 `92.41 → 51.0 ms` (**1.81×**), Win86 `85.96 → 40.7 ms` (**2.11×**).
  - `find_from_int_scan` (`eui`): Linux `210.2 → 156.8 ms` (**1.34×**), Win64 `225.92 → 166.1 ms` (**1.36×**), Win86 `251.77 → 187.9 ms` (**1.34×**).
- **Validação:** rebuilds `linux-x64`, `windows-x64` e `windows-x86`; `audit_perf_symbols.sh` **32/32 PASS**; `eutest` Linux **12/12 (100%)**; Win64/Win86 `eui.exe -batch` **6/6 PASS**; testes de borda `INT-DBL` e `MININT / -1` (+ grade `-50..50 × -13..13`) aprovados.

### Unificação da Suíte `benchmarks/` & Rodada Completa (`v4.1.0` × `v4.2.0-threaded.7` × `unreleased`, `INS-060`)
- **Unificação:** sincronizados scripts e notas de `/home/doug/thread-bench/` em `benchmarks/` (`audit_perf_symbols.sh`, `BENCHMARK_NOTES.md`, `REPORT_REGRESSIONS_T3_TO_T6.md`, `run_bench.sh`, `lib/gen_*_report.ex`, `lib/old_glibc_math_shim.c`, `runtime/02_*` e `runtime/05_*`). Adicionado `benchmarks/bins/` ao `.gitignore`.
- **Correções na suíte:**
  - `benchmarks/lib/bench_common.e`: buffer reutilizável `g_timer_buf` (zero `allocate`/`free` em `bench_now()`), `STAT_STDDEV` e novas colunas opcionais `max_s`/`stddev_s` no CSV.
  - `benchmarks/run_bench.sh`: `--abba`, `--cooldown <sec>`, log de `loadavg` e registro de `ST-09`.
  - Aumento de escala dos 3 probes `< 2 ms` (`coop_8_tasks_yield`, `direct_call_baseline`, `empty_call_frame_overhead`).
  - Novo `benchmarks/single/09_st_sieve_cow_find.ex` (`sieve8k_cow_find` + `find_from_int_scan`).
  - `benchmarks/audit_perf_symbols.sh`: **`PASS=32 FAIL=0 SKIP=0`** (com checagens de `find_from` e `-funswitch-loops`).
- **Resultados (`20261225_151936`, `--default --abba --cooldown 1`, `1.313` medições, `0` divergências de checksum):**
  - `sieve8k_cow_find` (`unreleased` vs `t.7`): **`-33.8%` Win86 `euc`** (`-36.0%` vs `4.1.0`), **`-19.1%` Win64 `euc`** (`-17.4%` vs `4.1.0`), **`-6.8%` Win64 `eui`** (`-23.6%` vs `4.1.0`).
  - **Achado real (`ST-09` + `objdump`):** `linux-x64 euc find_from_int_scan` regrediu `+22.3%` vs `t.7` (`121.86 → 149.02 ms`, `CV=0.9%`) por desalinhamento de 16/32 bytes (`0x9eb0 → 0x9eb2`, cruzando `0x9ec0`).
  - Registrada lista priorizada de alvos de baixo ruído (`CV < 10%`) em `benchmarks/BENCHMARK_NOTES.md` (Seção 9) para decisão do próximo passo.

### Otimizações de Backend Baseadas em `demo/bench/sieve8k.ex` (`INS-059`)
- **`source/be_runtime.c` (`find_from`):** extraído o helper frio `EU_NOINLINE_COLD find_from_int_slow()` para o caso `INT-DBL`, eliminando o `fldz`/`fildll`/`fstp` especulativo que o GCC 14 gerava no caminho rápido de inteiros (beneficia `eui` e `euc`).
- **`source/buildsys.e`:** adicionado `-funswitch-loops` às flags do GCC em código traduzido (`euc`), retirando checagens `if (step >= 0)` invariantes de dentro de laços `for ... by step`.
- **`source/compile.e` (`opFOR` / `opASSIGN_SUBS` / `opENDFOR_GENERAL`):** adicionado `scan_for_hoist_unique()` para fazer *hoisting* seguro do check COW `!UNIQUE(seq)` (protegido pela condição de entrada do laço) em laços `for` simples que apenas atribuem inteiros sem destrutor a uma sequência `SC_PRIVATE`.
- **Resultados medidos (`sieve8k.ex`, `8192×8192`):**
  - Loop interno do `euc` reduzido para **4 instruções (16 bytes)** (`movq $0`, `add`, `cmp`, `jge`).
  - `linux-x64` `euc` (ABBA): `0.33–0.34 s` → **`0.29–0.30 s`** (~`-13%`).
  - `windows-x64` cross-traduzido `sieve8k_w64.exe`: **`0.249 s`** (`eui.exe`: `0.917 s`).
- **Validação:** rebuilds `linux-x64` e `windows-x64` (`eu.a`, `eub`, `eui`, `euc`) limpos; `eutest` Linux **20/20 (100%)** (`t_int_opt_safety`, `t_937`, `t_autoclose`, `t_loop`, `t_flow`, `t_search`, `t_sequence`, `t_delete`, `t_tasks`, `t_threads` — interpretado + traduzido); teste de borda `find_from` `INT-DBL` em `eui`/`euc`; Win64 `eui.exe -batch` 4/4 + `sieve8k_w64.exe`.

### Limpeza & Reorganização do Repositório (Legados DOS/Watcom/Mercurial, Sem Push/Tag)
- **Eliminação de `bin/` no root:**
  - Removidos `bin/make31.exw` (patch Win3.1) e `bin/edx.bat` (MS-DOS/Win9x).
  - Movido `bin/eucoverage.ex` → `source/eucoverage.ex`.
  - Movidos `bin/{bench,bugreport,buildcpdb,edx,euloc}.ex` e `bin/ecp.dat` → `tools/`.
  - Atualizadas todas as referências em `source/Makefile.gnu`, `source/build.mak`, `tests/t_bundled.e` e `docs/eu.cfg`.
- **Pastas removidas:** `.vscode/`, `.devcontainer/` e `tutorial/` (anotada criação futura de roteiro moderno de tutorial em `project_docs/human/ROADMAP.md` e `project_docs/ai/ROADMAP.json`).
- **Limpeza em `source/`, `include/` e `demo/`:**
  - Removidos legados `source/autoexec_update.exw`, `source/configure.bat`, `source/fixline.ex`, `source/pcre/{Makefile,objects}.wat`, `source/{overview,source,translator}.doc`, regra órfã `License.txt` de `source/Makefile.gnu`, `*.wat` de `.gitattributes`, `demo/preproc/.hgeol` e `tests/.hgeol`.
  - Removidos todos os blocos `#ifdef __WATCOMC__`, `EWATCOM` e `EOW` em `include/euphoria.h`, `source/global.h`, `source/be_main.c`, `source/be_callc.c`, `source/be_execute.h`, `source/be_execute.c`, `source/be_machine.c`, `source/be_runtime.c`, `source/be_syncolor.c` e `source/mkver.c`.
  - Mantido `include/` intacto (apenas removido o guard `__WATCOMC__` de `include/euphoria.h`).
- **Validação:** builds completos `linux-x64` e `windows-x64` verdes; Linux `t_bundled.e`, `t_euphoria_info.e`, `t_condcmp.e` e `make test-threads` (13/13) aprovados; Windows x64 `eui.exe -batch` `t_euphoria_info.e` (`24` passed) e `t_threads.e` (`66` passed) aprovados.

### Bundle `eu-lvgl` (`v0.2.1`) & Versão com Tag Git em `-v` / `--version` (Sem Tag/Push)
- **`bundle.json`:** habilitada a extensão `lvgl` (`xfox26/eu-lvgl`, `tag: v0.2.1`, 7/7 assets verificados no GitHub).
- **Exibição da tag atual nas ferramentas (`-v` / `--version`):**
  - `source/mkver.c` + `source/Makefile.gnu`: `mkver` agora extrai a tag Git atual (`git describe --tags --abbrev=0 --match "v*"`, com fallback para `GITHUB_REF_NAME` quando `GITHUB_REF_TYPE=tag`), grava na 4ª linha de `ver.cache` e emite `#define SCM_TAG` em `be_ver.h` (com `.git/HEAD`, `.git/packed-refs` e `.git/refs/tags/*` como pré-requisitos).
  - `.github/workflows/{ci,euphoria}.yml`: adicionado `fetch-tags: true` no checkout.
  - `source/be_machine.c:eu_info()` + `include/euphoria/info.e`: exposto `SCM_TAG` como 9º elemento de `eu_info()` e adicionada `info:version_tag()` (fallback `"v" & version_string_short()`), preservando `version_string_short()` (`"4.2.0"`).
  - Banners atualizados para `Threaded Euphoria <Ferramenta> <version_tag()> <REL_TYPE>`:
    - `eui`, `euc`, `eudis` (`source/cominit.e`), `eubind` & `eushroud` (`source/il.e` com novo `-v`/`--version`), `eub` (`source/backend.ex` com `-v`/`--version` apenas quando não-bound), `eutest` (`source/eutest.ex`), `eudist` & `eucoverage` (`--version`, mantendo `-v` como verbose).
  - Recursos Windows (`.rc`): `version_info.rc`, `eui.rc`, `euiw.rc`, `euc.rc`, `eub.rc`, `eubw.rc` atualizados para `Threaded Euphoria`.
- **Validação (sem push/tag):** rebuild completo `linux-x64` e `windows-x64`; todas as ferramentas Linux exibiram `v4.2.0-threaded.7`; `t_euphoria_info.e` (`eui` Linux e `eui.exe -batch` Win64), `t_condcmp.e`, `make test-threads` (13/13) e Win64 `t_threads.e` (42 passed / 0 failed) passaram 100%.

---

## 2026-12-21

### Release `v4.2.0-threaded.7`
- Atualizado `bundle.json` com as 5 novas releases publicadas (7/7 assets cada verificados no GitHub): `eu-json v0.1.2`, `eu-sqlite v0.1.2`, `eu-audio v0.1.1`, `EULibCurl v0.1.1` e `paho.mqtt.euphoria v0.1.1`.
- Promovido `CHANGELOG.md` para `[v4.2.0-threaded.7]` cobrindo o Bundle atualizado, o sync de `tools/build_bundle_docs.py` (`70e2843e`) e o fix de CI `5aef3748` (`checkout` no job `release`).
- Criada e enviada a tag anotada `v4.2.0-threaded.7` para disparar o build/release oficial no GitHub Actions.
- **Publicada e marcada como `Latest`:** run [`50944219682`](https://github.com/xfox26/threaded_euphoria/actions/runs/50944219682) (`14/14` jobs verdes), 13 artefatos (`6` Pure + `6` Bundle + `SHA256SUMS.txt`).

### Sincronização de `tools/build_bundle_docs.py` e `.gitignore`
- Atualizado `tools/build_bundle_docs.py` a partir de `eu-ecosystem/build_bundle_docs.py` (commits `e32c0725` e `17f07a1d`):
  - `slugify()` alinhado ao padrão GFM / `gen_ext_docs.py` (corrige o `[BUG-011]` de âncoras quebradas na tabela `## Modules` do manual HTML offline).
  - `format_inline()` / `_link_sub()` agora separam fragmentos `#anchor` antes de checar `.endswith(".md")`, reescrevendo `./API.md#anchor` → `./api.html#anchor`.
- Adicionado `__pycache__/` ao `.gitignore`.
- Verificado que nenhum outro script/template do `eu-ecosystem` está copiado no repositório; apenas as tags em `bundle.json` permanecem atrás das novas releases publicadas das 5 extensões (`eu-json v0.1.2`, `eu-sqlite v0.1.2`, `eu-audio v0.1.1`, `EULibCurl v0.1.1`, `paho.mqtt.euphoria v0.1.1`).

### Release `v4.2.0-threaded.6`
- Promovido `CHANGELOG.md` para `[v4.2.0-threaded.6]` incluindo a tabela de performance corrigida via `ABBA` (sem *thermal throttling*) e a política GCC 14 / MinGW-w64 14-win32 (`debian:trixie`).
- Atualizado `.github/workflows/euphoria.yml` para extrair automaticamente a seção `[<tag>]` de `CHANGELOG.md` para `body_path` do GitHub Release.
- Adicionado TODO de pausa térmica / modo `--abba` / `runs=5+` em `/home/doug/thread-bench/BENCHMARK_NOTES.md`.
- Criada e enviada a tag anotada `v4.2.0-threaded.6` para disparo do build oficial.

### Triagem `ABBA` de `REPORT_REGRESSIONS_T3_TO_T6.md` (`INS-058`)
- **Conclusão:** re-execução controlada em ordem `ABBA` (mitigando *thermal throttling* do i7-10510U e comparação não intercalada de `--skip-cached`) mostrou que **quase todas** as regressões `P0/P1` reportadas (`shared_get_20k_1T`, `shared_add_1T`, `frozen_at_20k_1T`, `cond_var_pingpong`, `yield_storm_8T`, `io_mixed_pool_8T`, `file_io_hash_*`, `mandelbrot_static_split`, `win-x86 tight_int`, `seq_loop_local_privates`) eram artefatos térmicos/de scheduler — com `t.6.test` **igualando ou superando `t.3`** (ex.: `win-x64 euc shared_get_20k_1T` `-8.0%`, `linux-x64 euc shared_get_20k_1T` `-16.7%`, `linux-x64 eui yield_storm_8T` `-13.6%`, `win-x86 eui io_mixed_pool_8T` `~-11%`, `win-x86 eui yield_storm_8T` `~-6%`).
- **Único delta real isolado:** `linux-x64 eui tight_int_loop_dispatch` (`+10.8%`, `28.0/28.7 → 31.4/31.5 ms`), causado exclusivamente pelo deslocamento de fronteira de 32B (DSB/JCC) no `do_exec` após a correção `L_MULTIPLY` (`BUG-006`, 5 instruções mais curto). O mesmo `be_execute.c` no `t.6.test eub` rodou em **`26.5 ms`** (mais rápido que `t.3 eui`).
- **Flags rejeitadas (nenhuma alteração em código):** `-falign-labels=16/32`, `-falign-jumps=16`, `-O3` e remoção de `-fno-gcse -fno-crossjumping` em `be_execute.c` pioraram `empty_call`, `double_alloc`, `fp_trig` e `recursion_tak`, mantendo `-O2 -DNDEBUG -fno-gcse -fno-crossjumping`.

### Recuperação de Performance `t.3 → t.5` & Fixação do Compilador (`INS-057`, `v4.2.0-threaded.6.test`)
- **Diagnóstico (`v4.2.0-threaded.3` vs `v4.2.0-threaded.5`):** runtime paralelo (`be_thread.c`, `be_alloc.c`, `be_tls.*`, `be_task.c`, `be_pcre.c`) sem alterações. As regressões vinham de: (1) loop em `sub->u.subp.temps` em todo `L_RETURNF`/`L_RETURNP` (`source/be_execute.c:4663`); (2) `DeRef(_limit)` espúrio em loops `for` inteiros (`source/compile.e:3305,4697`); (3) troca acidental de compilador no CI (`GCC 14.2` / `MinGW 14-win32` em `t.3` vs `ubuntu-24.04` `GCC 13.3` / `MinGW 13-win32` em `t.5`).
- **Política de compilador documentada:** atualizados `project_docs/human/BUILD_GUIDE.md` e `project_docs/ai/CONTEXT.md` fixando `GCC 14` + `MinGW-w64 14-win32` como baseline oficial.
- **Correções aplicadas (zero regressão de bugs):**
  - `source/be_execute.c` + `source/emit.e` + `source/parser.e`: removido o loop em `sub->u.subp.temps` de `return_p`; adicionado `emit_deref_temp()` e `for_save_syms_stack` para limpar apenas temps de `for` ativos em `return` antecipado (custo zero no caminho rápido).
  - `source/compile.e`: em `opASSIGN()`, só chama `create_temp(targetsym, NEW_REFERENCE)` quando `not TypeIs(targetsym, TYPE_INTEGER) or HasDelete(targetsym) or HasDelete(sourcesym)`.
  - `.github/workflows/euphoria.yml`: job `build` fixado em `container: debian:trixie` com validação de versão `^14` para todas as 6 plataformas.
- **Validação & Staging (`/home/doug/thread-bench/bins/v4.2.0-threaded.6.test`):**
  - Builds GCC 14.2 / MinGW-w64 14-win32 concluídos para `linux-x64`, `linux-x86`, `windows-x64` e `windows-x86`.
  - Testes: Linux `eutest` **16/16 (100%)**, `make test-threads` **13/13**, `ASan` **4/4**, `TSan` **4/4**; Windows x64 e x86 `eui.exe -batch` **6/6** + cross-traduzidos `.exe` **2/2** cada; `audit_perf_symbols.sh` **30/30 PASS** (`windows-x86 do_exec jmp * = 407`, idêntico a `t.3`).
  - Resultados A/B (`t.3` vs `t.6.test`): Linux `eui` `std_map` `21.1 → 20.7 ms`, `std_sort` `24.8 → 24.4 ms`, `tak` `46.6 → 48.3 ms` (era `56.0 ms` em `t.5`); Linux `euc` `tight_int` `3.1 → 2.7 ms`, `empty_call` `2.2 → 2.0 ms` (era `3.07 ms` em `t.5`), `multi_global` `15.8 → 7.3 ms`; Win64 `eui` `std_map` `26.4 → 26.4 ms`, `tak` `52.2 → 55.9 ms` (era `67.2 ms` em `t.5`); Win86 `eui` `tak` `54.4 → 54.6 ms` (era `76.7 ms` em `t.5`), `pcre_regex_find` `89.0 → 86.7 ms`.

### Correção `[BUG-012]` (`INS-056`) — Constantes Inicializadas em Runtime em Executáveis `eubind`/`eub`
- **Contexto:** após a publicação do release Bundle `v4.2.0-threaded.4` (14/14 jobs verdes, 13 assets, `SHA256SUMS.txt` OK, E2E isolado zero-config Linux x64 51/51 e Windows x64 NTFS 29/29 `eui.exe` + `euc.exe` PASS), testes adicionais com `eubind`/`eub` revelaram que workers falhavam ao usar constantes inicializadas em runtime (ex.: `define_c_func` / `ext/json/doc.e` retornando `C routine mma() needs 6 arguments, not 3`, `t_process.e` travando e `t_audio_threads.e` 4/13).
- **Causa-raiz:** `source/il.e:OutputSymTab()` substituía `NOVALUE` por `0` em `M_CONSTANT` nomeadas; `source/backend.e` então gravava `0` comprimido em `lit_string` com ponteiro não-nulo em `eu_il_raw_st[i].obj`, fazendo `eu_interp_capture_snapshot_common()` pular essas constantes ao clonar o snapshot para threads filhas. Além disso, `il.e:203-206` continha um branch dormente que deletaria entradas `M_CONSTANT` com `NOVALUE` ao preservá-lo, e `chmod +x` no Unix estava condicionado a `if not quiet then`.
- **Correção:**
  - `source/il.e`: preserva `NOVALUE` para todos os `M_CONSTANT`, remove o branch dormente de deleção e move `chmod +x` para fora de `if not quiet then`.
  - `source/be_execute.c`: extrai `eu_symtab_is_snapshot_slot()` com compatibilidade retroativa para arquivos `.il` legados onde o byte comprimido `2` (`0 - MIN1B`) representa `NOVALUE` de constante inicializada em runtime.
  - `tests/t_threads.e`: adicionada seção 8 cobrindo constantes inteiras e sequences inicializadas em runtime em workers (`eui`, `euc` e `eubind`/`eub`).
- **Validação:** recompilados `eubin`, `linux-x64` (`eub`, `eui`, `eubind`, `eushroud`) e `windows-x64` (`eub.exe`, `eubw.exe`, `eui.exe`, `euiw.exe`, `eubind.exe`, `eushroud.exe`). **PASS** em `make test-threads` (13/13), Linux `euc t_threads.e`, Linux `eubind`+`eub` (`t_threads.e` default/`-quiet` com `chmod +x`/`-full_debug`, `t_process.e`, `diag6.ex` com `ext/json` `r2={1,42}`, `t_audio_threads.e` **13/13 100%**), compatibilidade `eushroud` antigo + `eub` novo (`r2={1,42}`), e Windows x64 NTFS (`eui.exe` + `eubind.exe`+`eub.exe` em `t_threads.e` e `WIN64_NOCFG_BUNDLE_OK=42`).

### Release `v4.2.0-threaded.5`
- Promovido `CHANGELOG.md` para `[v4.2.0-threaded.5]` e criada a tag para publicar o Bundle de 5 extensões já com a correção do `[BUG-012]` (`eubind`/`eub`).

---

## 2026-12-20

### Zero-Config Real (`eui`/`euc`/`eubind`) e Bundle de 5 Extensões (`v4.2.0-threaded.4`, `INS-055`)
- **`source/pathopen.e`:** `exe_path()` agora resolve nomes via `e_path_find()` + `fs:canonical_path()`, e `GetDefaultArgs()` injeta automaticamente `-i <eu_root>/include` e `-eudir <eu_root>` (quando `include/euphoria.h` existe), garantindo funcionamento sem `eu.cfg` nem `EUDIR`.
- **`source/traninit.e`:** default de `compiler_type` no Windows alterado de `COMPILER_WATCOM` para `COMPILER_GCC`.
- **`source/il.e`:** no Unix, `eubind` agora procura `<eu_dir>/bin/eub` antes de `/usr/bin/eub` e `/usr/local/bin/eub`.
- **`bundle.json`:** habilitadas as 5 extensões prontas (`json v0.1.1`, `sqlite v0.1.1`, `audio v0.1.0`, `eulibcurl v0.1.0`, `mqtt v0.1.0`); `lvgl` permanece desabilitada (postergada).
- **`.github/workflows/euphoria.yml`:** `bin/eu.cfg` portátil sem caminhos fixos (`/usr/local/threaded-euphoria` / `C:\threaded-euphoria` removidos) e extração em staging por pacote para consolidar `THIRD_PARTY_NOTICES.txt` sem sobrescrita.
- **Validação local:** recompilados `eubin`, `linux-x64` (`eui`/`euc`/`tools`) e `windows-x64` (`eui.exe`/`euc.exe`/`tools`). Smoke tests zero-config **sem `eu.cfg`** e **sem `EUDIR`/`EUINC`/`EUCOMPILEDIR`** passaram no Linux x64 (`eui` direto, `./eui`, via `PATH`, `euc`, `eubind`) e Windows x64 (`eui.exe`, `euc.exe -nobuild`, `eubind.exe -con`), além de `make test-threads` **13/13 PASS**.

### Correção `INS-054` — Entry Point `DllMain` em DLLs MinGW-w64 (`euc -dll`)
- **Causa-raiz:** em DLLs Windows compiladas com MinGW-w64, `DllMainCRTStartup` chama `DllMain`, não `LibMain` (`source/compile.e:7487`), deixando `EuInit()`/`EuUninit()` sem execução automática em `DLL_PROCESS_ATTACH`/`DLL_PROCESS_DETACH`.
- **Correção (`source/compile.e:7482-7502,7644`):** emitido `BOOL WINAPI DllMain(HINSTANCE hDLL, DWORD Reason, LPVOID Reserved)` sob `#if defined(__GNUC__)` (mantendo `LibMain` para compiladores legados), chamando `EuInit()` em `DLL_PROCESS_ATTACH` e `EuUninit()` em `DLL_PROCESS_DETACH && Reserved == NULL`; atualizado `int EuInit()` para `int EuInit(void)`.
- **Validação:** recompilados `build-eubin/euc`, `build-linux-x64/euc` e `build-windows-x64/euc.exe`. **PASS** em `libfull_w64.dll` (exporta `DllMain` ao lado de `EuInit`/`EuUninit`, inicializa literal `double`, `sequence` global e `delete_routine`, retorna `compute_with_globals(10) = 19`, dispara `DLL_DTOR_FIRED` durante `FreeLibrary`, `FreeLibrary ok = 1`) e em `libfull.so` no Linux (`LINUX_LIBFULL_OK` + `DLL_DTOR_FIRED`).

### Correção `INS-053` — Alias de DLL no Windows (`euc -dll`) e Compatibilidade Estrita C23 (`-std=gnu23`)
- **Windows `-dll` (`source/c_decl.e:1877-1888` + `source/compile.e:init_dll()`):**
  - Movida a diretiva `#if INTPTR_MAX == INT32_MAX` para fora da string literal C em `__attribute__ ((alias (...)))` (eliminando `missing terminating " character`).
  - Removida a decoração *stdcall* `@<bytes>` no Windows x64 (mantida `@<N*4>` no Win32).
  - Adicionado protótipo `void EuUninit(void);` antes de `LibMain()` em `init_dll()`.
- **Compatibilidade C23 (`include/euphoria.h` + `source/compile.e`):**
  - Atualizados 21 protótipos sem parâmetros em `include/euphoria.h` (`Command_Line`, `show_console`, `Dpower`, `Dand_bits`, `Dand`, `Dremainder`, `Cleanup`, `init_literal`, `make_arg_cv`, `good_rand`, `setran`, `ClearScreen`, `Date`, `task_yield`, `task_list`, `task_clock_stop`, `task_clock_start`, `InitTask`, `check_has_console`, `eu_sizeof`, `getKBchar`) e `void init_literal(void);` em `source/compile.e:7606`.
  - Adicionadas assinaturas tipadas `(void)` / `(object, ...)` nos casts de função de `CALL_FUNC`/`CALL_PROC` (`source/compile.e:4746-4788`).
- **Validação:** recompilados `build-eubin/euc`, `build-linux-x64/euc` e `build-windows-x64/euc.exe`.
  - **PASS** Windows x64 `euc -dll`: `libtest_w64.dll` exporta `add_one` e `noop_p`; `libint_w64.dll` carregada via `open_dll()` no `eui.exe -batch` retornou `add_one_i(41) = 42`.
  - **PASS** Windows x86: `libtest.c` compilou limpo com `i686-w64-mingw32-gcc -c`.
  - **PASS** Linux `euc -dll` / `-dll -debug` (`libtest.so`, `libtest_dbg.so` + `dlopen`) e Win64 `euc -debug` (`ok d=3.14 len=3`).
  - **PASS** `gcc -std=gnu23` em todos os **23 arquivos `.c` gerados** de `t_threads.e` (incluindo `thread.c`) e nos 3 de `repro_dbg.ex` (`-debug`).
- **Achado paralelo pré-existente (não alterado):** em DLLs MinGW-w64, `DllMainCRTStartup` invoca o stub padrão `DllMain`, não `LibMain` (`compile.e:7487`), portanto `EuInit()`/`EuUninit()` não rodam automaticamente em `DLL_PROCESS_ATTACH`/`DLL_PROCESS_DETACH`.

### Correção `INS-052` — `euc -debug` e `euc -dll` (`uninit_eu()` + `<stdlib.h>` em `include/euphoria.h`)
- **Causa-raiz:**
  1. `source/compile.e:uninit_eu()` não incluía `<stdlib.h>` (erro `implicit declaration of function 'free'` no Linux GCC 14) nem declarava `extern void EFree(char *ptr);` em `_WIN32` (erro `implicit declaration of function 'EFree'` no MinGW-w64).
  2. `uninit_eu()` ainda referenciava os globais removidos `double_blocks` e `double_blocks_allocated` (movidos para `eu_rt_tls_t` no `INS-040`).
  3. `include/euphoria.h` tinha declarações K&R legadas `char *malloc(size_t);` e `void exit(int);` que conflitavam com `<stdlib.h>` no GCC 14.
- **Correção:**
  - `source/compile.e:7427-7470`: adicionado `#include <stdlib.h>`, `extern void EFree(char *ptr);` em `_WIN32`, protótipos ANSI `(void)`, guards contra `NULL` e substituição do loop de `double_blocks` por `eu_alloc_thread_cleanup()`.
  - `include/euphoria.h`: substituídas as declarações conflitantes `char *malloc(size_t);` e `void exit(int);` por `#include <stdlib.h>`.
- **Validação:** recompilados `build-eubin/euc`, `build-linux-x64/{euc,eudbg.a,eusodbg.a}` (atualizando arquivos antigos de `2026-12-15`) e `build-windows-x64/euc.exe`. **PASS** em Linux `euc -debug` (`repro_dbg`, `t_multiassign.e`, `t_int_opt_safety.e`, `t_threads.e`), Linux `euc -dll` e `-dll -debug` (`libtest.so` e `libtest_dbg.so` + `dlopen`), Linux release (`repro_bug011_b.ex`) e Windows x64 `euc -debug` (`repro_dbg_w64.exe -batch`).
- **Achados paralelos pré-existentes (não alterados):** (a) Windows x64 `euc -dll` falha ao compilar alias de função exportada (`missing terminating " character` por quebra de linha antes de `@8`); (b) `gcc -std=gnu23 -c main-.c` aponta `void Cleanup();` sem parâmetros em `include/euphoria.h:287`.

### Correção `[BUG-011]` (`INS-051`) — `{} = fn()` / `{?} = fn()` Corrompia Declaração Inicializada Seguinte (`euc` e `eui`)
- **Causa-raiz:** `Multi_assign()` (`source/parser.e:1807`) não chamava `clear_op()`, `clear_op()` (`source/emit.e:682`) não limpava `inlined`/`inlined_targets`, e os casos `REF_TEMP`/`DEREF_TEMP` em `emit_op()` (`source/emit.e:1847`) deixavam `assignable = TRUE`. Como declarações de variáveis (`integer x = 0`, `atom a = ...`, `sequence s = ...`) usam `StartSourceLine(FALSE)` (sem `STARTLINE`), o `emit_op(ASSIGN)` da declaração seguinte reaproveitava o estado residual:
  - No `euc`: sobrescrevia o operando de `DEREF_TEMP <temp>` pelo alvo `<var>`, descartando `_1x = 0;` (SIGSEGV ao desempacotar `NOVALUE`) e vazando `<temp>`.
  - No `eui`: sobrescrevia o slot de retorno de função *inlined* (valor errado) ou disparava `variable has not been assigned a value` para funções não-*inlined*.
- **Correção:**
  - `source/emit.e`: movida `clear_op()` para depois de `clear_inline_targets()` para também zerar `inlined` e `inlined_targets`; adicionado `assignable = FALSE` em `case REF_TEMP` e `case DEREF_TEMP`.
  - `source/parser.e`: chamado `clear_op()` ao final de `Multi_assign()`.
- **Testes & validação:** adicionados testes de regressão em `tests/t_multiassign.e` (`{} =` e `{?} =` com funções *inlined*, não-*inlined*, `delete_routine`, literais, `atom`/`sequence` e escopo local); recompilados `build-eubin`, `build-linux-x64` e `build-windows-x64` (`eui`/`euc`). **PASS** em todos os scripts de reprodução (incluindo confirmação de `DeRef1(_50); _50 = NOVALUE; _1v4_218 = 0;` no C gerado), `t_multiassign.e` (Linux `eui`/`euc`, Win64 `eui.exe -batch` e `t_multiassign_w64.exe` cross-traduzido), `t_int_opt_safety.e` e `t_complex_assignment.e` (Linux `eui`/`euc`).
- **Observação paralela (pré-existente, não alterada):** `euc -debug` falhou ao compilar `main-.c` em `eu_uninit()` por declaração implícita de `free` (`#define EFree free` sem `<stdlib.h>`).

### Correção de CI (`INS-050`) — Condição de Corrida no Build Paralelo do PCRE (`make -j$(nproc)`)
- **Causa-raiz:** no run `50568512300` do `Threaded Euphoria CI` (`bd0f57e5`), o job `Build & Test (Linux x64 + Sanitizers)` falhou em `27s` com `ccache: error: Failed to read .../build-eubin/pcre/pcre_valid_utf8.o: No such file or directory`. A regra em `source/Makefile.gnu:1182` listava múltiplos alvos explícitos (`$(PREFIXED_PCRE_OBJECTS) : ...`), fazendo o GNU Make disparar **4 instâncias paralelas** de `make -C .../source/pcre all` sobre os mesmos arquivos `.o` sob `make JOBS=$(nproc) linux`.
- **Correção:**
  - `source/Makefile.gnu`: introduzido arquivo *stamp* `$(BUILDDIR)/pcre$(FPIC)/.stamp` para garantir que `$(MAKE) -C .../source/pcre all` execute **exatamente uma vez** por diretório de build (com fallback `@test -f $@ || $(MAKE) ... $@` caso um único `.o` seja apagado manualmente). Compatível com GNU Make 3.81+.
  - `source/pcre/Makefile`: adicionado `| $(BUILDDIR)/pcre$(FPIC)` como pré-requisito *order-only* de `$(PREFIXED_PCRE_OBJECTS)`, `mkdir -p` e limpeza de `$(BUILDDIR)/pcre$(FPIC)/.stamp` em `clean:`.
- **Validação local (`build-eubin`, `build.mak -j4`):** `sub-make count: 1`, cada arquivo (`pcre_valid_utf8.c`, `pcre_config.c`, `pcre_dfa_exec.c`) compilado **1 vez** (antes: 4x); remoção isolada de `pcre_valid_utf8.o` recompilou apenas esse arquivo; rebuild subsequente sem mudanças foi *no-op*.

---

## 2026-12-19

### Correção `[BUG-009]` (`INS-049`) — Leak de `refcount` em Parâmetros `U_UNUSED` no `euc`
- **Causa-raiz:** `opPROC()`, `call_proc`/`call_func` e `udt_clean_rt` sempre transferem 1 referência para cada parâmetro, mas `exit_block()` (`source/compile.e:4949`) pulava `CDeRef()` para qualquer símbolo `U_UNUSED`, incluindo parâmetros de rotina não usados (e destrutores `noop_dtor`).
- **Correção:** incluídos parâmetros `U_UNUSED` (`sym_usage(sym) = U_UNUSED and IsParameter(sym)`) em `exit_block()`. Variáveis locais não inicializadas e variáveis de `inline.e` (`U_USED` e `varnum >= S_NUM_ARGS`) não são afetadas.
- **Codegen verificado:** `_1noop_dtor(object)` emite `DeRef(...)`, `_1unused_seq(sequence)` emite `DeRefDSi(...)` e `_1unused_int(integer)` não emite `DeRef` (**0% de overhead**).
- **Testes & validação:** adicionada a seção 11 em `tests/t_int_opt_safety.e` (destrutores encadeados `[save, noop]` e `[noop, save]` + chamadas diretas `sequence`/`integer`); recompilados `build-eubin/euc`, `build-linux-x64/euc` e `build-windows-x64/euc.exe`. **PASS** em teste de vazamento 100k × 1024 elementos (`cnt=500000 MaxRSS_KB=11560`), Linux `eui`/`euc` `t_int_opt_safety.e`, `t_delete.e`, `t_937.e`, `t_autoclose.e`, Windows x64 `eui.exe -batch`, `t_int_opt_safety.exe` inteiro cross-traduzido no Windows x64 e `make test-asan` (4/4).

### Correção `[BUG-008]` e `[RISK-005]` (`INS-048`) — UAF em `udt_clean_rt()` e Protótipos C23
- **`[BUG-008]` (`source/be_runtime.c:1374`):** quando `pre_ref == 0`, `udt_clean_rt()` (usado pelo `euc`) fazia `ref -= 2` após chamar `rt00[rid].addr(o)`. Como a rotina traduzida emite `DeRef(_x)` ao retornar (`-1`), isso derrubava `ref` para `0` se o destrutor salvasse o parâmetro (`FreeD` prematuro / use-after-free) ou para `-1` se apenas lesse `x` (leak, pois `de_reference` checa `a->ref != 0`). Alterado para `ref -= 1;` (mantendo `udt_clean()` do interpretador em `-= 2`, pois `CALL_PROC` já equilibra o próprio par `RefDS`/`DeRef`).
- **`[RISK-005]` (`source/compile.e:7814-7873`):** atualizadas as declarações geradas de `init_literal`, `init_literalN` e `sqrt` para protótipos ANSI/C23 completos (`void init_literal(void)`, `extern double sqrt(double);`, `extern void init_literalN(void);`, `void init_literalN(void)`), eliminando erros `conflicting types` sob GCC 15 (`-std=gnu23`).
- **Testes & validação:** adicionada a seção 10 (`BUG-008`, `on_obj_dtor_save` direto e via `call_func`) em `tests/t_int_opt_safety.e`; recompilados `eubin`, `linux-x64` e `windows-x64`. **PASS** em Linux `eui`/`euc` `t_int_opt_safety.e`, `gcc -std=gnu23 -c init-.c`, Linux `euc` `t_delete.e`, Windows x64 `eui.exe -batch`, `t_int_opt_safety.exe` inteiro cross-traduzido no Windows x64 e `make test-asan` (4/4).
- **Achado separado pré-existente (`source/compile.e:4949`):** `opPROC()` sempre emite `RefDS`/`CRef` para argumentos, mas `exit_block()` omite `CDeRef` para parâmetros `U_UNUSED` (não utilizados), gerando leak de 1 referência em chamadas não-inlinadas com parâmetro não usado (antes mascarado pelo `-= 2` em `udt_clean_rt`). Registrado para correção isolada.

### Correção `[BUG-007]` (`INS-047`) — `HasDelete()` em Funções Não-Inlinadas com `delete_routine()`
- **Causa-raiz dupla (afetava Linux e Windows):**
  1. `source/compile.e:opDELETE_ROUTINE` (branch `else`, argumento não-literal): não chamava `SetBBType(target, ..., 1)`.
  2. `source/c_decl.e:HasDelete(s)`: consultava `BB_info` inclusive para símbolos `FUNC`/`TYPE`, deixando a entrada `dummy_bb` (`BB_TYPE = TYPE_NULL`, `BB_DELETE = 0`) criada pelo `opFUNC` mascarar `SymTab[sub][S_HAS_DELETE] = 1`.
- **Correção:** fix cirúrgico em `c_decl.e:272` e `compile.e:6529` (**0% de perda** para código sem `delete_routine`).
- **Testes & validação:** adicionado `make_dtor_int_noinline()` em `tests/t_int_opt_safety.e`; recompilados `eubin`, `linux-x64` e `windows-x64` (`translator`). **100% PASS** em Linux `eui`/`euc` (`t_int_opt_safety.e` 79/79, `t_937.e`, `t_autoclose.e`), Windows x64 `eui.exe -batch` e **`t_int_opt_safety.exe` inteiro cross-traduzido no Windows x64**.

### Correção `[BUG-006]` (`INS-046`) — Overflow de Multiplicação Inteira 64-bit (`compile.e` + `be_execute.c`)
- **Causa-raiz real:** `source/compile.e:1792` (`generalcode64`) e `source/be_execute.c:3643` (`L_MULTIPLY`) testavam `IS_ATOM_INT(p128)` em um produto `int128_t` cru — mas `IS_ATOM_INT(ob)` só verifica `ob > NOVALUE`, sem checar `<= MAXINT`. Produtos em `[2^62, 2^63 - 1]` (ex.: `922337203685477580 * 10`) escapavam da promoção para `NewDouble()` e sofriam *wrap* para `-2^63` na soma seguinte (afetando tanto literais em `scanner.e` quanto qualquer multiplicação 64-bit).
- **Correção (Opção B):** substituído por `__builtin_mul_overflow((intptr_t)a, (intptr_t)b, &p64) || (object)((uintptr_t)p64 + (uintptr_t)HIGH_BITS) >= 0` (mantendo `int128_t` apenas no caminho frio `NewDouble`), com fallback `p128 < MININT || p128 > MAXINT`.
- **Testes:** adicionados 15 testes de regressão `BUG-006` em `tests/t_int_opt_safety.e` (`ifdef BITS64`). Recompilados `eubin`, `linux-x64` e `windows-x64`.
- **Validação:** Linux `eui` + `euc` `t_int_opt_safety.e` PASS; `make test-threads` **13/13 PASS**; `TSan` **4/4** (0 races); `ASan` **4/4** (0 erros); Windows x64 `eui.exe -batch t_int_opt_safety.e` PASS; Windows x64 cross-translated `mini.exe` (`BUG-006` dinâmico + literais) PASS.
- **Achado paralelo registrado (`[BUG-007]` no `eu-ecosystem`):** `euc -plat WINDOWS -arch X86_64` emitiu `_1g_d += 1` sem `IS_ATOM_INT` guard em `t_int_opt_safety.e:61` (enquanto Linux `euc` emitiu o guard corretamente) — mantido fora deste commit para investigação isolada.

### Documentação Unificada do Bundle (`tools/build_bundle_docs.py`)
- Adicionado `tools/build_bundle_docs.py` (stdlib Python, zero dependências) para gerar documentação HTML unificada dos módulos do Bundle (`docs/ext/index.html`, `docs/ext/<nome>/{index,api,threading}.html` e `docs/ext/INDEX.md`) reutilizando o mesmo layout e `style.css` do manual offline base (`docs/offline-template.html`), além de injetar o link `Extensions` no `docs/index.html`.
- Conectado ao estágio `assemble-bundle` de `.github/workflows/euphoria.yml`.

## 2026-12-18

### Correção do CI/CD (`make test-tsan` e `make test-asan`) + Fix UBSan em `be_runtime.c`
- **`Makefile` (`test-tsan` e `test-asan`):** adicionados `-DEX86_64`, `-fsigned-char`, `-Isource/build-linux-x64/include`, objetos `source/build-linux-x64/pcre/*.o`, `-lib ../source/build-linux-x64/eu.a -nobuild` no `euc`, `-I.. -I../source -no-pie -lresolv -fno-tree-slp-vectorize` na compilação dos testes e `ASAN_OPTIONS=detect_leaks=0` (evitando falsos positivos do LeakSanitizer nas alocações de tempo de vida do processo). Corrige a falha `#error "Missing required architecture macros."` em `source/be_callc.c:60` no GitHub Actions.
- **`source/be_runtime.c:2207`:** cast dos operandos da macro `V(a,b)` do PRNG para `uint32_t`, eliminando UB de *left shift* assinado detectado pelo UBSan.
- **Verificação local:** `make test-tsan` **4/4 PASS** (0 *data races*) e `make test-asan` **4/4 PASS** (0 erros ASan/UBSan).

### Fases 4C + 4D + 4E (Modernização) — `std/process.e`, `std/sync/map.e` e `thread_dump()`
- **4C (`include/std/process.e`):** `process_run(cmd, timeout_sec = -1, on_chunk_rid = -1)` sem arquivos temporários, com 2 threads leitoras (`stdout`/`stderr`), canal unificado, `cancel_token` e captura de `exit_code` (`waitpid` / `GetExitCodeProcess`).
- **4D (`include/std/sync/map.e`):** mapa concorrente sharded (default 16 shards, `mutex_*` + `shared_*`) com `smap_create`, `smap_set`, `smap_get`, `smap_has`, `smap_delete`, `smap_add`, `smap_len`, `smap_keys`, `smap_clear`, `smap_destroy`.
- **4E (`include/std/thread.e`):** `thread_dump()` para introspecção formatada de todas as threads conhecidas, status e erros capturados.
- **Testes:** criados `tests/t_process.e`, `tests/t_sync_map.e` e `tests/t_thread_dump.e` (incluídos em `make test-threads`) e documentados em `docs/THREADING.md`.

### Fase 4B (Modernização) — `std/parallel.e` (Paralelismo de Dados Declarativo)
- Criado `include/std/parallel.e` (puro Euphoria, sobre `pool_*` + `std/sort.e` + `std/filesys.e`): `par_map`, `par_filter`, `par_reduce`, `par_sort`, `par_walk_dir` com fast-path sequencial para listas pequenas e ordem determinística.
- Criado `tests/t_parallel.e` (incluído em `make test-threads`) e documentado em `docs/THREADING.md`.
- **Validação:** `t_parallel.e` **PASS** em Linux `eui`, Linux `euc` e Windows x64 `eui.exe -batch`.

### Fase 4A (Modernização) — `cancel_token` Cooperativo em `std/thread.e` + Docs Zero-Config
- **Docs atualizados:** `docs/installing.txt` e `docs/THREADING.md` refletem a resolução automática de `<eu_root>/include` e `<eu_root>/lib/` no `open_dll()` (com `eu.cfg`/`makecfg` opcionais).
- **`cancel_token` em `include/std/thread.e`** (puro Euphoria, zero mudanças em C, integrado ao `chan_select()`): `cancel_create(timeout_sec = -1)`, `cancel_fire`, `cancel_is_set`, `cancel_chan`, `cancel_wait`, `cancel_destroy`.
- **Correção de relógio monotônico:** substituído `time()` (tempo de CPU no Linux) por `clock_gettime(CLOCK_MONOTONIC)` (POSIX) / `GetTickCount64()` (Win32) + detecção direta de expiração via `deadline_won` no `cancel_wait()`.
- **Validação:** `tests/t_cancel_token.e` **PASS** em Linux `eui`, Linux `euc` e Windows x64 `eui.exe -batch`; adicionado ao alvo `make test-threads`.

### Fase 3 (Modernização) — `README.md`, Issue Templates, `CONTRIBUTING.md` e `CHANGELOG.md`
- **README.md reformulado:** badges no topo, link direto para `releases/latest`, instalação zero-config, tabela **Pure vs. Bundle**, comparativo OpenEuphoria 4.2.0 vs. Threaded Euphoria, resumo de benchmarks reais (`ST-08` + delta médio vs `4.1.0`) e instruções via `Makefile` da raiz.
- **Governança comunitária:** criados `.github/ISSUE_TEMPLATE/bug_report.yml`, `.github/ISSUE_TEMPLATE/feature_request.yml`, `CONTRIBUTING.md` (exigindo TSan/ASan limpo) e `CHANGELOG.md` na raiz.

### Fase 2 (Modernização) — Zero-Config, `Makefile`, `bundle.json` e CI/CD Pure + Bundle
- **Estrutura de pastas e limpeza:** `demo/thread-bench/` movido para `benchmarks/`; removido `packaging/` inteiro (`source/`, `unix/`, `win32/` — foco em arquivos portáteis `.tar.gz`/`.zip`); limpos artefatos locais `dist/` e `release/`; `.gitignore` atualizado (`/source/Makefile`, `benchmarks/results/`, `benchmarks/build_tmp_*/`).
- **Portabilidade Zero-Config (extract-and-run):**
  - `source/pathopen.e`: adicionado fallback automático para `<eu_root>/include` relativo ao executável.
  - `source/be_machine.c` (`OpenDll`): resolução thread-safe de `<eu_root>/lib/<nome>` via `/proc/self/exe` (Linux) e `GetModuleFileNameA` (Windows) + fallback `EUDIR/lib/` e SO (**sem** `SetDllDirectoryW`).
  - `makecfg.sh` / `makecfg.bat` mantidos como utilitários opcionais.
- **Ergonomia de build & Bundle:** criados `Makefile` na raiz (`linux`, `windows`, `test-threads`, `test-tsan`, `test-asan`, `bench`, `release`, `clean`) e `bundle.json` (6 extensões inicialmente `"enabled": false`, usando `linux-arm`).
- **CI/CD:** criado `.github/workflows/ci.yml` (`linux-x64` + `test-threads` + `test-tsan` + `test-asan` + cross-compile `windows-x64`) e adicionado estágio `assemble-bundle` ao `.github/workflows/euphoria.yml` com validação `SHA256SUMS.txt`.
- **Validação:** rebuild incremental `linux-x64` e `windows-x64` concluídos; testes reais de **extract-and-run zero-config** (`include std/thread.e` + `open_dll("<eu_root>/lib/...")` sem `EUDIR`/`eu.cfg`/`LD_LIBRARY_PATH`) passaram em **ambos** Linux x64 e Windows x64 (`=> 42`); `make test-threads` **8/8 PASS** + `eui.exe -batch t_threads.e` PASS.

### Fase 1 (Modernização) — Limpeza de Legado, `.vscode` e `docs/THREADING.md`
- **Legado removido:** `.hgeol`, `.hgignore`, `source/.hgeol`, `file_id.diz`, `source/Makefile.wat`, `packaging/win32/euphoria-ow.iss`, `packaging/win32/setenv-ow.bat`, e empacotadores antigos `packaging/{archlinux,debian,osx,slackware}/`.
- **Referências limpas:** removidas entradas de `file_id.diz` em `packaging/win32/euphoria.iss`; limpo `.vscode/settings.json` (removidos `*.wat`, `**/.hgeol`, `**/.hgignore`).
- **Resíduos locais removidos:** `ex.err`, `License.txt`, `include/std/thread - Copia.e:Zone.Identifier`, `tests/example.log`.
- **Documentação comunitária:** criado `docs/THREADING.md` (em inglês) cobrindo modelo `_Thread_local`, API de `std/thread.e` e `std/try.e`, FFI/callbacks com auto-attach e boas práticas (complementando `project_docs/`).
- **Validação:** 8/8 suítes de concorrência/segurança (`t_threads.e`, `t_thread_errors.e`, `t_thread_ffi.e`, `t_thread_pool.e`, `t_thread_tasks.e`, `t_foreign_callback.e`, `t_try.e`, `t_int_opt_safety.e`) passaram em `eui`.

### Otimização do `ST-08` (`multi_global_rw_hotloop` no `euc`) — `INS-045`
- **Diagnóstico A/B (desmontagem `objdump` + microbenchmark):** identificadas 2 causas distintas para a regressão `2.04x–3.03x` no `euc`:
  1. **Dupla indireção no Windows (`_WIN32`):** `EU_RT_PUB->f_user_globals` relia TEB + ponteiro a cada acesso global (`26.9 ms` → `13.9 ms` no Win64 só com *hoisting*).
  2. **Stall de *store forwarding* do `-ftree-slp-vectorize` (GCC 14, todas as plataformas):** como `_0eu_globals_t` agrupa globais independentes de forma contígua, o GCC 14 `-O2` vetorizava `g_e`/`g_f` em `movdqu %fs:0xdf8(%r14), %xmm0` + `psrldq` + `paddq`, travando o pipeline x86-64.
- **Correção:**
  - `source/c_decl.e`: separado `_0G_LOAD` de `_0G` em `DeclareFileVars()` e adicionado *hoist* `#ifdef _WIN32` (`_0eu_globals_t * const _0g_fn = _0G_LOAD;`) em `GenerateUserRoutines()`.
  - `source/buildsys.e`: adicionado `-fno-tree-slp-vectorize` às flags GCC do tradutor.
- **Resultados verificados (`ST-08 multi_global_rw_hotloop`, `euc`, `--default`, `chk=743433`):**
  - `windows-x64`: `24.80 ms` → **`7.3 ms`** (`3.40x` mais rápido, **`-10.8%` vs `OldBin 8.18 ms`**)
  - `windows-x86`: `21.73 ms` → **`7.4 ms`** (`2.94x` mais rápido, **`-30.6%` vs `OldBin 10.66 ms`**)
  - `linux-x64`: `14.65 ms` → **`8.8 ms`** (`1.66x` mais rápido, `0` instruções `movdqu`/`paddq`)
- **Testes:** `linux-x64` `euc` 12/12 PASS; `windows-x64` e `windows-x86` `t_threads.exe` PASS (`emutls=0`); `ST-01`, `ST-03` e `ST-07` sem regressões.

### Correção dos *Leaks* de `refcount` do `INS-039` + 3 Bugs Correlatos (`INS-044`)
- **Retorno *inlined* em construtor de sequência (`euc`, INS-039 #3):** `source/inline.e` removia `inline_target` do bloco *inline* via `Pop_block_var()` sem recolocá-lo no bloco pai. Adicionados `Block_var_enclosing()` (`source/block.e`) e `push_block_header()`/`pop_block_header()` (`source/parser.e`) ao redor das expressões de cabeçalho de `if`/`elsif`/`while`/`for` para liberar `inline_target` corretamente mesmo quando o corpo condicional/loop é pulado (e no `S_BLOCK` da rotina em inlining deferido).
- **Temp de limite/incremento de `for` (`euc` e `eui`, INS-039 #4):** `source/compile.e:opASSIGN()` agora registra `create_temp(targetsym, NEW_REFERENCE)` e `opENDFOR_GENERAL()` descarta temps com `NEW_REFERENCE` (cobrindo saída normal, `exit` e *early return* via `dispose_all_temps`). Em `eui`, `source/emit.e` evita marcar `TempInteger()` em cópias de variáveis `M_NORMAL` usadas em `for`, permitindo que `DEREF_TEMP` libere inteiros *boxed* com `delete_routine`.
- **Correções extras descobertas pelos testes:**
  - `source/inline.e`: em `eui`, ao retornar uma função *inlined* dentro de outra (`return make_dtor_int(77)`), adicionado `DEREF_TEMP` após `{ASSIGN, gs, {INLINE_TARGET}}` para `INLINE_TEMP`.
  - `source/be_execute.c`: `return_p:` agora libera `sub->u.subp.temps` (pulando `pc[3]` quando `result_ptr != NULL`), evitando retenção de temps de `for` em *early return*.
  - `source/c_decl.e:837`: corrigido crash do `euc` (`slice lower index is less than 1 (0)`) para variáveis globais com nome `< 6` caracteres (falta de curto-circuito do `and` em atribuição).
- **Verificação:** 12 novos testes de regressão adicionados em `tests/t_int_opt_safety.e` (60 asserts): **Linux x64 `eutest` 32/32 (100%)**, **Windows x64 `eui.exe -batch` 4/4 + `t_ios64.exe` PASS** e **Windows x86 `eui.exe -batch` 4/4 + `t_ios86.exe` PASS**.

### Sincronização dos Docs de Controle — Release Automatizado por Tag (`v4.2.0-threaded.3`)
- Atualizados `project_docs/ai/STATE.json` e `project_docs/ai/CONTEXT.md` para refletir a tag `v4.2.0-threaded.3` (`bbbd19a4`) e o fato de que o workflow `.github/workflows/euphoria.yml` já compila e publica automaticamente os releases multi-arquitetura a cada nova tag `v*` (removendo `optional_multi_arch_release_v4_2_0_threaded_3` de `next_phase`).

---

## 2026-12-17

### CI/CD Automatizado por Tags, Identidade `Threaded Euphoria` e Pacote Enxuto
- **Identidade nos binários (`source/msgtext.e`):** atualizados os nomes exibidos em `-v` para `Threaded Euphoria Interpreter`, `Threaded Euphoria to C Translator` e `Threaded Euphoria Binder`, diferenciando claramente de instalações *vanilla* do OpenEuphoria.
- **Versão (`source/mkver.c`):** adicionado `-s` ao `git show` para evitar despejar o diff inteiro em `ver.cache` em clones rasos (`fetch-depth: 1`) no CI.
- **Configuração portátil (`makecfg.sh`, `README.md`):** `makecfg.sh` agora detecta também `ARM` e `ARM64` (além de `X86`/`X86_64`) e só aguarda `<Enter>` em terminal interativo; adicionada seção de instalação no `README.md` com aviso e instruções para executar `makecfg.sh` / `makecfg.bat` (ou ajustar `bin/eu.cfg`).
- **GitHub Actions (`.github/workflows/euphoria.yml`):** reescrito para `ubuntu-24.04` com disparo exclusivo por tags `v*` (e `workflow_dispatch`):
  - Job `docs` gera o manual HTML offline (com `eudoc` + `creole`) uma única vez.
  - Job `build` compila todas as 6 plataformas (`linux-arm`, `linux-arm64`, `linux-x86`, `linux-x64`, `windows-x86`, `windows-x64`) sequencialmente por alvo (evitando race no `build.mak`), valida `eui -v` (banner + hash do commit) no `linux-x64`, e monta pacotes enxutos contendo apenas `bin/` (executáveis + todos os `*.a` da plataforma + `eu.cfg`), `demo/` (incluindo `threads/` e `thread-bench/`), `docs/` (HTMLs direto na raiz de `docs/`, sem subpasta `html/`), `include/`, `README.md`, `LICENSE` e `makecfg.{sh,bat}`.
  - Job `release` (`permissions: contents: write`) gera `SHA256SUMS.txt` e publica a GitHub Release automaticamente para tags `v*`.

### Suíte de Benchmarks Integrada ao Repositório (`demo/thread-bench/`)
- **Inclusão oficial no pacote:** adicionada a suíte completa de benchmarks em `demo/thread-bench/` (`single/01..08`, `parallel/01..04`, `runtime/01..05`, `lib/{bench_common.e,workloads.e,gen_md_report.ex,gen_html_report.ex}`, `eu.cfg`, `README.md`).
- **Execução direta no pacote (sem `OldBin`/`NewBin`):**
  - `demo/thread-bench/run_bench.sh` (Linux/Unix) e `demo/thread-bench/run_bench.ps1` / `run_bench.bat` (Windows) adaptados para auto-detectar `eui`/`euc` a partir do pacote extraído (`../../bin`), build local (`../../source/build-*`) ou `PATH`, gerando relatórios CSV, Markdown e HTML5 com gráficos SVG offline em `demo/thread-bench/results/`.
  - `.gitignore`: adicionados `demo/thread-bench/results/` e `demo/thread-bench/build_tmp_*/`.
- **Verificação:** `run_bench.sh --quick --mode both --suite parallel` (Linux x64 `eui` + `euc`: 100% `[OK]`) e `run_bench.ps1 -Quick -Mode eui -Suite parallel` (Windows x64 `eui.exe`: 100% `[OK]`).

### Otimização de Performance — Passo 5 (Final): Hotpaths FFI/Callback/Tasks, Auditoria Estática e Validação Completa (`INS-043`)
- **Micro-otimizações no runtime C:**
  - `source/be_runtime.c`: `general_call_back()` agora realiza uma única checagem inline de flags TLS (`eu_rt_tls_get_raw()`) no caminho rápido e delega threads externas/não-anexadas para `EU_NOINLINE_COLD general_call_back_foreign()`, removendo `jmp_buf` (200 B), `setjmp()`, 2 chamadas cross-TU e o zero-fill `cb_args[9] = {0}` do caminho rápido de threads anexadas.
  - `source/be_machine.h` e `source/be_machine.c`: `eu_c_routine_count()` transformado em `static inline` sobre `eu_c_routine_count_atomic` (`memory_order_acquire`), eliminando a chamada cross-TU dentro de `call_c()`.
  - `source/be_task.c`: cache único do ponteiro `_tls` em `task_yield()`, `scheduler()`, `run_task()` e `run_current_task()`, e `init_task()` marcado como `noinline, cold` no Windows (reduzindo leituras TEB de 26–36 para 1–2).
- **Novas ferramentas e documentação em `/home/doug/thread-bench`:**
  - Criado `audit_perf_symbols.sh` (**30/30 PASS** nas 3 plataformas: `0` `emutls` Windows, `>= 50` `jmp *` em `do_exec`, `0` `_assert` em `NewDouble`, TEB cache em `do_exec`/`NewDouble`/`task_yield`/`scheduler`/`run_task`, `0` chamadas frias em `general_call_back` e `0` chamada cross-TU em `call_c`).
  - Criada a sonda cirúrgica `single/08_st_codegen_and_tls_probes.ex` (compatível com `OldBin` e `NewBin`), atualizados os binários e `include/euphoria.h` em `NewBin/{linux-x64,windows-x64,windows-x86}`, e atualizados `README.md` e `AI_DIAGNOSTIC_HANDOFF.md` com notas detalhadas para futuros agentes de IA.
- **Validação final completa:**
  - `linux-x64`: `eutest` **24/24 (100%)**, **TSan 5/5 (0 data races)**, **ASan 5/5 (0 erros)** (`t_threads`, `t_thread_ffi`, `t_foreign_callback`, `t_thread_tasks`, `t_int_opt_safety`).
  - `windows-x64` e `windows-x86`: `eui.exe` **20/20 PASS**; `thread-bench` `parallel --quick` PASS e `runtime --quick` PASS.
  - **Matriz oficial completa (`results/bottlenecks_20261217_195051.md`, `ST-01`..`ST-08`, `--default`, `NewBin` final vs `OldBin 4.1.0`):**
    - `windows-x64 | eui`: **`-29.6%`** de média (**mais rápido que `OldBin`** em 28/29 casos!)
    - `linux-x64 | eui`: **`-19.8%`** de média (28/29 casos!)
    - `windows-x86 | eui`: **`-11.8%`** de média (26/29 casos!)
    - `linux-x64 | euc`: **`-4.3%`** de média (25/28 casos!)
    - `windows-x86 | euc`: **`+4.1%`**, `windows-x64 | euc`: **`+6.9%`** (**0** regressões CRITICAL originais restantes; `ST-06 c_qsort_with_callback` supera o `OldBin` em `-55.9%` Linux eui, `-16.0%` Linux euc, `-10.1%` Win64 eui, `-6.0%` Win86 euc, `-2.4%` Win64 euc; `ST-05 coop_8_tasks_yield` supera em `-30.7%` Win86 euc e `-30.9%` Linux eui).
- **Backlog catalogado para otimização futura (`INS-043`):** a nova sonda `ST-08` (`multi_global_rw_hotloop`) revelou uma oportunidade futura de *hoisting* de `_0eu_globals_t * const _0g = _0G;` no prólogo de funções `euc` com muitas globais de módulo em loop fechado.

### Otimização de Performance — Passo 4: Agrupamento das Globais do `euc` (`_0eu_globals_t`) + Eliminação das 12 *Scratch Globals* `EU_TLS` (`ADR-011` / `INS-042`)
- **Implementação:**
  - `source/c_decl.e`, `source/symtab.e`, `source/compile.e`: todas as variáveis globais de módulo, `_0switches` e literais string/double emitidos pelo tradutor `euc` foram agrupados em uma única `typedef struct _0eu_globals { ... } _0eu_globals_t` em `main-.h` dividida em 3 faixas contíguas (`[0..snap_count-1]` = `_0switches` + globais copiadas no snapshot; `[snap_count..mod_count-1]` = `_cases` de switch; `[mod_count..total_count-1]` = literais).
    - **Windows (`_WIN32`):** `_0G` lê `EU_RT_PUB->f_user_globals` (via slot inline TEB do Passo 2); a thread principal vincula `&_0eu_globals_main` em `WinMain()`/`EuInit()` após `eu_rt_tls_init_main()`; workers e *foreign C threads* alocam/copiam de `&_0eu_globals_init` via `eu_thread_register_user_globals()` em `source/be_thread.c` (CRT heap puro, liberado na saída após `_0tls_cleanup()`).
    - **Linux/POSIX (`!_WIN32`):** único `EU_TLS _0eu_globals_t _0eu_globals_tls` (zero indireção, zero `malloc`/`free` por thread).
  - `include/euphoria.h`, `source/be_thread.h`, `source/be_thread.c`: adicionados `eu_tls_pack_array`, `eu_tls_unpack_array`, `eu_tls_cleanup_array` e `eu_thread_register_user_globals`, reduzindo `_0tls_pack`, `_0tls_unpack` e `_0tls_cleanup` de arrays de até 6.718 ponteiros na pilha (54 KB) para 3 linhas de código cada.
  - `source/compile.e`: eliminadas todas as **12 *scratch globals* `EU_TLS`** (`peek*_addr`, `poke*_addr`, `temp_d`, `temp_dbl`), convertidas em variáveis locais de bloco C em `binary_op`, `opFLOOR_DIV` (corrigindo também truncamento upstream de `double` para `eudouble`), `opPEEK` e `opPOKE`, e removido `EU_TLS` do `stack_base` não utilizado.
- **Auditoria estática (`objdump` / `nm`):**
  - **`windows-x64` e `windows-x86`:** **0** chamadas `__emutls_get_address` em `eu.a`, `eui.exe` (antes **27.995**!), `euc.exe`, `eub.exe` e em todos os **16** executáveis `.exe` traduzidos de teste!
- **Resultados verificados (`euc`, `--default`, checksums 100% idênticos) — agora também o tradutor `euc` empata ou supera o `OldBin 4.1.0` single-threaded!**
  - **`ST-07 | double_alloc_free_churn`:** Win64 `291.26 ms` → **`85.2 ms`** (**3.42x** vs baseline; **-22.5% mais rápido que `OldBin 109.88 ms`**!); Win86 `284.26 ms` → **`60.8 ms`** (**4.68x** vs baseline; **mais rápido que `OldBin 61.05 ms`**!).
  - **`ST-07 | fpu_sin_cos_sqrt_math`:** Win64 `96.71 ms` → **`48.4 ms`** (**-9.5% vs `OldBin 53.50 ms`**); Win86 `86.41 ms` → **`36.6 ms`** (`min 35.8 ms`, paridade `OldBin 35.94 ms`).
  - **`ST-03 | seq_loop_module_globals`:** Win64 `23.38 ms` → **`8.2 ms`** (**2.85x**); Win86 `51.33 ms` → **`16.4 ms`** (**3.13x**); Linux `11.30 ms` → **`5.3 ms`** (**0.993x** vs locais — zero overhead TLS!).
  - **`ST-02` (`windows-x64 | euc`):** todos os 4 probes superam o `OldBin` (`seq_alloc_append` **`15.9 ms`** vs `17.40 ms`; `aliased_rhs_slice` **`32.6 ms`** vs `34.74 ms`; `sprintf_tls_collect` **`62.1 ms`** vs `78.40 ms`; `mixed` **`28.0 ms`** vs `30.35 ms`). No `windows-x86 | euc`, `aliased_rhs_slice` (`23.8 ms` vs `30.22 ms`, -21.2%), `sprintf` (`72.0 ms` vs `89.98 ms`, -20.0%) e `mixed` (`31.1 ms` vs `42.48 ms`, -26.8%) também superam o `OldBin`!
  - **`ST-05 | coop_8_tasks_yield` (`euc`):** Win64 `0.796 ms` → **`0.27–0.30 ms`** (11,75M yields/s, **mais rápido que `OldBin 0.347 ms`**!); Win86 `1.120 ms` → **`0.22–0.24 ms`** (13,36M yields/s, **4.7x** vs baseline).
- **Testes:** `linux-x64` `eutest` **24/24 (100%)**; `windows-x64` `eui.exe` **10/10** + `euc` **8/8** (`emutls=0`); `windows-x86` `eui.exe` **10/10** + `euc` **8/8** (`emutls=0`) ✅.

## 2026-12-16

### Otimização de Performance — Passo 3: Cache de `tls` em `do_exec` + Flags Release `-O2 -DNDEBUG` e *Computed Goto* (`INS-041`)
- **Implementação:**
  - `source/Makefile.gnu`: substituído `-Os` por `-O2 -DNDEBUG` em `EOSMING` para builds de release (mantendo `EDEBUG=1` com `-g3 -O0 -Wall` e asserts ativos), após auditar todos os `assert()` em `source/be_*.c` (zero efeitos colaterais). Adicionada regra dedicada para `be_execute.o` com `BE_EXEC_OPT_FLAGS=-fno-gcse -fno-crossjumping` em release, impedindo o GCC 14 de colapsar o *computed goto* da VM em um único salto indireto.
  - `source/be_execute.c`: em `_WIN32`, `do_exec()` carrega `eu_rt_tls_t * const _eu_tls = eu_rt_tls_get();` uma única vez na entrada da VM com redirecionamento escopado (`#define eu_rt_tls_get() (_eu_tls)` / `#undef` no fim da função), reduzindo de **276 → 1** as leituras de TEB (`%gs:`/`%fs:`) dentro da VM (incluindo `FreeD` e `EU_RT_PUB`). No Linux/POSIX manteve-se o acesso direto Local-Exec `%fs:offset` (zero registradores extras consumidos).
- **Auditoria estática (`objdump`):**
  - Saltos indiretos `jmp *` em `do_exec`: `linux-x64` **1 → 357**; `windows-x64` **1 → 364** (`%gs:` **276 → 1**); `windows-x86` **1 → 407** (`%fs:` **276 → 1**).
  - `NewDouble`: **0** `_assert`/`__assert_fail` nas 3 plataformas e **0** *spills* x87 na pilha no caminho rápido (16–18 instruções diretas em `st(0)`).
- **Resultados verificados (`ST-07`, `ST-02`, `ST-05` `--default`, checksums 100% idênticos) — o interpretador `eui` agora supera o `OldBin 4.1.0` single-threaded nas 3 plataformas!**
  - **`windows-x64 | eui`:** `tight_int_loop` **`28.1 ms`** (-21.1% vs `OldBin 35.61 ms`); `empty_call_frame` **`32.5 ms`** (-37.4% vs `OldBin 51.90 ms`); `double_alloc_free_churn` **`134.3 ms`** (-22.6% vs `OldBin 173.43 ms`, **2.65x** vs baseline); `seq_inplace_mutate` **`41.5 ms`** (-42.5% vs `OldBin 72.21 ms`); `fpu_sin_cos_sqrt` **`65.1 ms`** (-7.4% vs `OldBin`).
  - **`windows-x86 | eui`:** `tight_int_loop` **`28.6 ms`** (`min 25.1 ms`, -12.8% vs `OldBin 32.79 ms`); `empty_call_frame` **`23.8 ms`** (-38.7% vs `OldBin 38.80 ms`); `double_alloc_free_churn` **`92.2 ms`** (-23.1% vs `OldBin 119.92 ms`, **3.36x** vs baseline); `seq_inplace_mutate` **`42.9 ms`** (-22.2% vs `OldBin 55.17 ms`); `fpu_sin_cos_sqrt` **`47.5 ms`** (-10.0% vs `OldBin`).
  - **`linux-x64 | eui`:** `tight_int_loop` **`25.2–27.4 ms`** (-23% vs `OldBin 32.91 ms`); `empty_call_frame` **`30.8–34.5 ms`** (-34% vs `OldBin 47.04 ms`); `seq_inplace_mutate` **`42.1–44.4 ms`** (-29% vs `OldBin 59.18 ms`); `double_alloc_free_churn` **`115.1–125.7 ms`** (mais rápido que `OldBin 131.99 ms`).
  - **`ST-02` (`windows-x64 | eui`):** todos os 4 probes superam o `OldBin` (`seq_alloc_append` **`24.8 ms`** vs `30.07 ms`, -17.5%; `aliased_rhs_slice_cow` **`40.2 ms`** vs `45.76 ms`, -12.2%; `sprintf_tls_collect` **`70.7 ms`** vs `827 ms`, **11.7x**; `mixed_alloc_slice_sprintf` **`58.3 ms`** vs `362.5 ms`, **6.2x**).
  - **`ST-05` (`coop_8_tasks_yield` `eui`):** Win64 **`0.35–0.40 ms`** (9,1M yields/s, ~3.5x vs baseline); Win86 **`0.40 ms`** (3.3x vs baseline).
  - **`ST-07 | euc`:** `windows-x64 fpu_sin_cos_sqrt` caiu para **`51.4 ms`** (mais rápido que `OldBin 53.50 ms`); `double_alloc_free_churn` caiu para `121.8 ms` (Win64) e `96.0 ms` (Win86) — o restante dessa diferença é causado pelas *scratch globals* `EU_TLS` emitidas pelo `euc` (`temp_d`/`temp_dbl`), alvo direto do Passo 4.
- **Testes:** `linux-x64` `eutest` **24/24 (100%)**; `windows-x64` `eui.exe` **10/10** + `euc` `t_threads.e` PASS; `windows-x86` `eui.exe` **10/10** + `euc` `t_threads.e` PASS ✅.

### Otimização de Performance — Passo 2: Consolidação do TLS de Runtime (`eu_rt_tls_t`) + Slot Inline no TEB do Windows (`ADR-010`)
- **Motivação:** O MinGW-w64 `14-win32` do Debian compila cada variável `_Thread_local` como `call __emutls_get_address` (27.995 chamadas em `eui.exe`), causando *overhead* severo exclusivo do Windows (2x–4,6x em `NewDouble`, `EMalloc`, `EFree`, `do_exec` e `task_yield`) e *spills* x87 `fstpt`/`fldt` na pilha.
- **Implementação:**
  - `source/be_tls.h` e `source/be_tls.c` + `include/euphoria.h`: todas as **56 variáveis `EU_TLS`** do runtime C foram consolidadas em uma única struct `eu_rt_tls_t` (com prefixo público ABI `eu_rt_tls_public_t` no offset 0).
  - **Linux/POSIX:** armazenamento nativo `_Thread_local` (`eu_rt_tls_storage` + `eu_rt_pub_tls`), zero indireção.
  - **Windows (`windows-x64` / `windows-x86` — Opção A aprovada):** único slot `TlsAlloc()` (`eu_rt_tls_slot`) inicializado automaticamente via `__attribute__((constructor))` antes de `main`/`WinMain`, com leitura inline forçada (`EU_ALWAYS_INLINE`) direto de `TEB.TlsSlots` (`%gs:0x1480` no Win64, `%fs:0xE10` no Win86 quando `slot < 64`, *fallback* `noinline, cold` para `TlsGetValue` se `slot >= 64` ou `-DEU_WIN_NO_TEB_TLS`). Workers e *foreign C threads* alocam/liberam `eu_rt_tls_t` via CRT heap puro (`INS-023`).
  - `source/be_alloc.c`: marcado `new_dbl_block()` como `noinline, cold` (evitando que o GCC `-Os` empilhe 5 registradores callee-saved no caminho rápido de `NewDouble`).
  - `source/compile.e`: substituídos acessos diretos a `tcb[current_task].tid` por `eu_task_self_tid()` e `string_ptr` por `EU_RT_PUB->f_string_ptr`.
  - Atualizados todos os 7 headers e 12 arquivos `.c` do runtime (`be_alloc`, `be_execute`, `be_task`, `be_runtime`, `be_machine`, `be_symtab`, `be_w`, `be_thread`, `be_rterror`, `be_debug`, `be_decompress`) e `source/Makefile.gnu`.
- **Auditoria estática (`nm` / `objdump`):**
  - `windows-x64/eu.a` e `windows-x86/eu.a`: **0** referências a `__emutls_get_address`!
  - `eui.exe` (Win64 & Win86): **0** `emutls` e **0** `call eu_rt_tls_get` em `NewDouble`, `EMalloc`, `EFree`, `do_exec`, `run_task`, `task_yield` e `general_call_back` (100% leitura inline `%gs:0x1480` / `%fs:0xE10`).
- **Resultados verificados (`ST-07` / `ST-05` / `ST-02` `--default`, Baseline → Passo 2, vs `OldBin` 4.1.0):**
  - **`windows-x64 | eui` (TODOS os 6 probes do `ST-07` já são mais rápidos que o `OldBin 4.1.0` single-threaded!):**
    - `double_alloc_free_churn`: `355.73 ms` → **`150.1 ms`** (**2.37x** vs baseline; **-13.5% mais rápido que `OldBin`** `173.43 ms`)
    - `tight_int_loop_dispatch`: `65.63 ms` → **`33.7 ms`** (**1.95x**; **-5.4% mais rápido que `OldBin`** `35.61 ms`)
    - `empty_call_frame_overhead`: `53.48 ms` → **`41.2 ms`** (**-20.6% mais rápido que `OldBin`** `51.90 ms`)
    - `seq_inplace_mutate_256`: `92.29 ms` → **`63.2 ms`** (**-12.5% mais rápido que `OldBin`** `72.21 ms`)
    - `fpu_sin_cos_sqrt_math`: `109.69 ms` → **`62.8 ms`** (**-10.7% mais rápido que `OldBin`** `70.29 ms`)
    - `string_concat_append_120x`: `18.96 ms` → **`12.0 ms`** (**-5.7% mais rápido que `OldBin`** `12.72 ms`)
  - **`linux-x64 | eui` (TODOS os 6 probes do `ST-07` já são mais rápidos que o `OldBin 4.1.0`!):**
    - `double_alloc_free_churn`: `139.77 ms` → **`119.3 ms`** (**-9.6% vs `OldBin`** `131.99 ms`); `tight_int_loop`: `60.80 ms` → **`31.2 ms`** (**-5.2% vs `OldBin`**); `empty_call_frame`: `50.99 ms` → **`40.3 ms`** (**-14.3% vs `OldBin`**).
  - **`windows-x86 | eui`:** `double_alloc_free_churn`: `310.03 ms` → **`118.7 ms`** (**2.61x**; mais rápido que `OldBin` `119.92 ms`!); `fpu_sin_cos_sqrt_math`: `88.14 ms` → **`52.5 ms`** (paridade/mais rápido que `OldBin` `52.75 ms`).
  - **`windows-x64/x86 | euc` (`ST-07`):** `double_alloc_free_churn` caiu de `291.26 ms` → **`133.3 ms`** (Win64, **2.19x**) e `284.26 ms` → **`101.1 ms`** (Win86, **2.81x**); `tight_int_loop` / `empty_call_frame` / `seq_inplace_mutate` todos mais rápidos que `OldBin` nas 3 plataformas!
  - **`ST-05` (`coop_8_tasks_yield` `eui`):** Win64 `1.36 ms` → **`0.50 ms`** (**2.72x**); Win86 `1.32 ms` → **`0.50 ms`** (**2.64x**).
  - **`ST-02` (`windows-x64 | eui`):** `seq_alloc_append_nested` `41.16 ms` → **`30.5 ms`** (paridade `OldBin 30.07 ms`); `sprintf_tls_collect_storm` `93.89 ms` → **`76.3 ms`** (**10.8x mais rápido que `OldBin`** `827 ms`).
- **Testes:** `linux-x64` `eutest` **24/24 (100%)**; `windows-x64` `eui.exe` **10/10** + `euc` **6/6**; `windows-x86` `eui.exe` **10/10** + `euc` **6/6** (incluindo `t_threads`, `t_thread_pool`, `t_thread_ffi`, `t_thread_errors`, `t_thread_tasks`, `t_foreign_callback`, `t_tasks`, `t_int_opt_safety`, `t_937`, `t_autoclose`) ✅.

### Otimização de Performance — Passo 1: Correção das Regressões Upstream 4.2.0 (`793ba705` e `eba00e97`)
- **Diagnóstico (`thread-bench` `OldBin 4.1.0` vs `NewBin 4.2.0`):** comprovado via inspeção do C/IL gerado e disassembly que a lentidão de **9x–12x no `euc`** e **+57%–+89% no `eui`** não era causada pelo multithreading, mas por dois commits upstream do OpenEuphoria 4.2.0: `793ba705` (ticket:937, que desabilitou globalmente `TYPE_INTEGER` em `parser.e`/`compile.e` e `IsInteger()` em `emit.e`) e `eba00e97` (que desativou otimizações de operações binárias inteiras via `if 0 and` em `compile.e:2066`).
- **Correções implementadas (100% compatíveis com `t_937.e`, `t_autoclose.e` e inteiros grandes 31/63-bit):**
  - `source/parser.e`, `source/c_decl.e`, `source/compile.e`: restaurado `TYPE_INTEGER` seletivamente para variáveis `integer` sem destructor, propagando `S_HAS_DELETE` em `SetBBType`, `UpdateSymTab`, `opRETURNF`, `opPROC`/`opFUNC`, `opDELETE_ROUTINE`, `opRHS_SUBS`, `opASSIGN_I`, `op*_IFW_I` e `opINTEGER_CHECK` (rebaixando para `TYPE_ATOM` apenas símbolos efetivamente associados a `delete_routine`).
  - `source/keylist.e`: corrigido bug upstream onde `delete_routine` (`E_PURE`) e `delete` (`E_OTHER_EFFECT`) permitiam constant-propagation incorreto sobre globais modificadas por destructors → atualizados para `E_ALL_EFFECT`.
  - `source/compile.e` (`FoldInteger` + `binary_op`): removida desativação `if 0 and` e corrigido bug upstream de `FoldInteger()` que usava `MININT`/`MAXINT` do host em vez de `TMININT`/`TMAXINT` do target (com clamp exato de 52 bits).
  - `source/emit.e` + `source/be_execute.c`: restaurado `IsInteger()` para variáveis `integer` (eliminando `INTEGER_CHECK`/`DEREF_TEMP` extras e restaurando opcodes `*_I`), com guardas `unlikely` nos 13 opcodes `*_I` da VM para delegar ao caminho genérico (`Ref`/`DeRef`/`DBL_PTR`) se qualquer operando/destino contiver destructor em runtime.
  - `tests/t_int_opt_safety.e`: nova suíte de regressão cobrindo destructors em `integer` (local, global, parâmetro, `=`, `+=`, `-=`, sequência, worker threads) e aritmética de fronteira 31/63-bit.
- **Resultados verificados (`ST-07` `--default`, antes → Passo 1, vs `OldBin` 4.1.0):**
  - `windows-x86 | euc` `tight_int_loop`: `35.11 ms` → **`3.00 ms`** (**11.7x** mais rápido; `OldBin`: `2.88 ms`); `seq_inplace_mutate`: `29.26 ms` → **`2.50 ms`** (**11.7x**; **mais rápido que `OldBin`** `2.69 ms`!); `empty_call_frame`: `13.68 ms` → **`1.80 ms`** (**7.6x**; **mais rápido que `OldBin`** `1.83 ms`!).
  - `windows-x64 | euc` `tight_int_loop`: `33.34 ms` → **`3.00 ms`** (**11.1x**; `OldBin`: `2.93 ms`); `seq_inplace_mutate`: `32.45 ms` → **`2.70 ms`** (**12.0x**; **mais rápido que `OldBin`** `3.22 ms`!); `empty_call_frame`: `8.67 ms` → **`2.00 ms`** (**4.3x**; **mais rápido que `OldBin`** `2.44 ms`!).
  - `linux-x64 | euc` `tight_int_loop`: `27.92 ms` → **`3.70 ms`** (**7.5x**); `seq_inplace_mutate`: `25.14 ms` → **`3.20 ms`** (**7.9x**); `empty_call_frame`: `9.03 ms` → **`2.90 ms`** (**3.1x**).
  - `eui` `tight_int_loop`: `windows-x64` `65.63 ms` → **`39.5 ms`** (`min 37.7 ms`); `linux-x64` `60.80 ms` → **`44.7 ms`** (`min 40.1 ms`).
- **Testes:** `linux-x64` `eutest` **24/24 (100%)** (`t_937`, `t_autoclose`, `t_int_opt_safety`, `t_tasks`, `t_math`, `t_thread*`, `t_foreign_callback`, `t_try`); `windows-x64` e `windows-x86` `eui.exe` **10/10** + `.exe` traduzidos **4/4** ✅.
- **Bugs upstream adicionais documentados para backlog (`INS-039`):** vazamento de 1 ref no `inline.e` ao dar inline em função que retorna `delete_routine` dentro de `{...}`, e vazamento de 1 ref no temporário de limite de `opFOR`/`FinalDeRef` quando o limite do `for` é `d_ptr` com destructor.

### Fix Windows MinGW-w64 — Paridade de Precisão x87 FPU (`long double` / `eudouble`) entre Main e Workers
- **Causa raiz identificada via benchmark `thread-bench`:** no Windows x64 (MinGW-w64), `eudouble` usa `long double` de 80 bits (x87). O CRT do MinGW-w64 inicializa a thread principal em precisão estendida de 64 bits (`FCW = 0x037F`), enquanto `_beginthreadex()` entrega workers no padrão MSVC de 53 bits (`FCW = 0x027F`), causando divergência determinística (~0,5%) em cálculos iterativos sensíveis como Mandelbrot (`840349` na main vs `835675` nos workers).
- **Correção (`source/be_thread.c`):** capturado o `uint16_t` x87 `FCW` real da thread principal uma única vez em `eu_thread_runtime_init()` via `fnstcw` (com fallback `0x037F`) e restaurado via `fldcw` no início de `eu_worker_trampoline()` sob `#if defined(__MINGW32__) && (defined(__x86_64__) || defined(__i386__))`, sem alterar foreign C threads (`eu_thread_ensure_attached()`).
- **Teste unitário adicionado (`tests/t_threads.e`):** asserções de paridade bit-a-bit de precisão (`1.0 + 1e-17 > 1.0`) e checksum Mandelbrot iterativo entre thread principal e worker.
- **Verificação:**
  - `linux-x64`: `eutest t_threads.e` 2/2 (interpretado + traduzido) ✅
  - `windows-x64`: `eui.exe -batch t_threads.e` PASS, cross-translated `t_threads_win64.exe` PASS, e `thread-bench/parallel/01_par_cpu_logical_cores.ex --quick --csv` confirmado com checksum exato **`840349`** em `mandelbrot_1t_seq`, `mandelbrot_static_split` (`W=8`) e `mandelbrot_dynamic_pool` (`W=8`) ✅
  - `windows-x86`: `eui.exe -batch t_threads.e` PASS ✅
- **Release `v4.2.0-threaded.2` atualizado no GitHub:** recompilados `translator` + `tools` em `windows-x64` e `windows-x86`, reempacotados os dois `.zip` com smoke-test out-of-the-box (`docs/html` + `demo01` + `demo04` + `t_threads.e` 100% PASS) e enviados junto ao novo `SHA256SUMS.txt` para https://github.com/xfox26/threaded_euphoria/releases/tag/v4.2.0-threaded.2.

## 2026-12-15

### Documentação HTML Offline & Release Multi-Arquitetura `v4.2.0-threaded.2`
- **Novo conteúdo no manual oficial (`docs/` + `include/std/`):**
  - `docs/threading.txt`: novo mini-guia completo *"Native Multithreading in Euphoria"* cobrindo arquitetura 1:1 com heaps/globais isolados, snapshot no spawn, ciclo de vida (`thread_*`), mailboxes, canais estilo Go & `chan_select`, `shared_*` + `shared_add`, `shared_freeze`/`frozen_*`, mutexes & condvars, `pool_*`, isolamento de erros + `std/try.e`, modo híbrido com `task_*` cooperativo e C FFI/callbacks.
  - `include/std/thread.e` e `include/std/try.e`: todos os docstrings das rotinas e constantes convertidos para o formato nativo EuDoc/Creole (`Parameters`, `Returns`, `Comments`, `Example 1`, `See Also`, links cruzados `[[:...]]`) sem alterar o código executável.
  - `docs/tasking.txt`, `docs/welcome.txt`, `docs/release/4.2.0.txt` e `docs/manual.af`: atualizados para `Threaded Euphoria v4.2.0`, incluindo `std/thread.e`, `std/try.e`, `docs/threading.txt` e os 9 demos de `demo/threads/01..09`.
- **Refino Moderno do Manual Offline (Opção 2 — 100% offline `file://`):**
  - `docs/offline-template.html` e `docs/style.css`: HTML5 + UTF-8 preservando a paleta clássica do OpenEuphoria (`#184366` / `#2f8e65`), cabeçalho responsivo com atalhos rápidos (`TOC`, `Threading Guide`, `std/thread`, `std/try`, `API Reference`, `Index`), busca instantânea ao digitar sobre `js/search.js` (sem dependências externas; `prototype.js`/`scriptaculous.js` mortos removidos dos pacotes) e **218 páginas HTML** geradas com zero links quebrados (sem PDF).
- **Rebuild, empacotamento e smoke-test nas 6 plataformas (`v4.2.0-threaded.2`):**
  - Todas as 6 plataformas (`linux-x64`, `linux-x86`, `linux-arm64`, `linux-arm`, `windows-x64`, `windows-x86`) recompiladas com as correções CodeQL (`fdedab68`), empacotadas com `docs/html/` + `SHA256SUMS.txt` e validadas out-of-the-box sem `-i` (`demo/threads/01_hello_threads.ex` + `demo/threads/04_error_isolation_and_try.ex`) via nativo, QEMU (`i386`/`aarch64`/`arm`) e WSL2 Windows interop (`-batch`).
  - Release oficial publicado em https://github.com/xfox26/threaded_euphoria/releases/tag/v4.2.0-threaded.2 com 7 assets.

### Segurança & Qualidade — Correção dos 29 Alertas CodeQL (Code Scanning)
- **Auditoria completa dos 29 alertas abertos no GitHub Code Scanning (CodeQL):** confirmado via `git blame` que 0 alertas vieram do código de multithreading (todos os 29 eram herdados do código legado upstream do OpenEuphoria).
- **Bugs reais corrigidos no runtime C:**
  - `source/be_execute.c`: corrigido `analyze_switch()` onde `size_t debug_space` não era inicializada e o retorno de `snprintf` podia causar underflow/stack buffer overflow em `debug_buffer[500]` (`#28`); adicionado argumento ausente `MAX_OPCODE` em `RTFatal("BAD IL OPCODE: ...")` (`#29`) e ajustados format specifiers `PRIdPTR` (`#8–#11`).
  - `source/be_runtime.c`: substituída aritmética de overflow de ponteiro em `memcopy()` por checagem segura com `uintptr_t` preservando exatamente os códigos de retorno `-4`/`-5` (`#2–#3`); corrigidos format specifiers de `RTFatal` em `binary_op`, `CheckSlice` e `AssignSlice` (`#12–#15`).
  - `source/be_machine.c`, `source/be_rterror.c`, `source/be_task.c`: alinhados format specifiers de `RTFatal` usando `PRIdPTR`/`PRIuPTR`/`%d` compatíveis com 32/64 bits em Linux e Windows (`#4–#7`, `#16–#17`).
  - `source/rbt.c`: incluído `<stdio.h>` e trocado `%08x` por `%p` com `(void *)` nas rotinas de debug `debug_tree`/`RBT_Debug` (`#18–#27`).
- **GitHub Actions (`#1`):**
  - `.github/workflows/euphoria.yml`: adicionada permissão explícita `permissions: contents: read` e restringido o trigger para `on: workflow_dispatch:` (manual), evitando execução automática do workflow legado em `ubuntu-20.04`.
- **Verificação:**
  - `linux-x64`: recompilado (`library`, `shared-library`, `debug-library`, `debug-shared-library`, `backend`, `interpreter`) + `eutest` 20/20 (100% sucesso em `t_tasks`, `t_switch`, `t_sequence`, `t_threads`, `t_thread_errors`, `t_thread_tasks`, `t_thread_ffi`, `t_thread_pool`, `t_try`, `t_foreign_callback`) ✅
  - `windows-x64`: recompilado (`library`, `backend`, `interpreter`) com zero warnings de formato + 9/9 testes passando em `eui.exe -batch` ✅

## 2026-12-14

### Fase 5C — Empacotamento & Release Oficial `v4.2.0-threaded.1` Publicado no GitHub!
- **6 pacotes portáveis gerados e validados out-of-the-box** (binários stripados com `-g`, `bin/eu.cfg` relativo, `eu.a`/`euso.a`, `include/`, `demo/threads/01..09`, `README.md`, `LICENSE` + `SHA256SUMS.txt`):
  - `threaded-euphoria-v4.2.0-threaded.1-linux-x64.tar.gz` (`9.7 MB`)
  - `threaded-euphoria-v4.2.0-threaded.1-linux-x86.tar.gz` (`11 MB`)
  - `threaded-euphoria-v4.2.0-threaded.1-linux-arm64.tar.gz` (`9.8 MB`)
  - `threaded-euphoria-v4.2.0-threaded.1-linux-arm.tar.gz` (`9.4 MB`)
  - `threaded-euphoria-v4.2.0-threaded.1-windows-x64.zip` (`15 MB`)
  - `threaded-euphoria-v4.2.0-threaded.1-windows-x86.zip` (`14 MB`)
  - `SHA256SUMS.txt`
- **Smoke-test pós-empacotamento:** todos os 6 arquivos foram descompactados em diretório limpo e executaram `demo/threads/01_hello_threads.ex` sem flag `-i` (100% portável).
- **Release oficial publicado:** tag anotada `v4.2.0-threaded.1` enviada e publicada em https://github.com/xfox26/threaded_euphoria/releases/tag/v4.2.0-threaded.1 com os 7 assets e notas completas em inglês.

### Fase 5B — Matriz Multi-Arquitetura Completa Validada: 6/6 Plataformas Verdes (`45c0eb2d`)
- **Cross-compilers e emuladores instalados:** `gcc-i686-linux-gnu`, `gcc-aarch64-linux-gnu`, `gcc-arm-linux-gnueabihf` e `qemu-user` (`qemu-i386`, `qemu-aarch64`, `qemu-arm`).
- **Correções de portabilidade multi-arquitetura (`45c0eb2d`):**
  - `source/be_machine.c`: adicionado **trampolim JIT AArch64 nativo de 88 bytes** (17 instruções fixas + literais alinhados em 8 bytes) corrigindo o erro upstream `missing magic (9)` em `linux-arm64` (`INS-034`); corrigido `CallBack()` com `memcmp`/`memcpy` alinhamento-seguro e `__builtin___clear_cache()` para coerência de icache em ARM/ARM64.
  - `source/be_runtime.c`: habilitado `general_ptr_magic` em todos os alvos 32-bit `__unix` (`linux-x86` e `linux-arm`), eliminando thunks PC-relativos PIE do GCC 14 (`__x86.get_pc_thunk.ax`) que causavam `SIGSEGV` em callbacks (`INS-033`).
  - `source/be_alloc.h`: corrigida guarda `!__GLIBC_PREREQ(2, 38)` removendo `|| defined(EARM)` que conflitava com `strlcpy`/`strlcat` da glibc 2.41 em `linux-arm` (`INS-035`).
  - `demo/threads/07_hybrid_tasks_and_ffi.ex`: prefixo `'+'` (`__cdecl`) em `"+qsort"` e `call_back({'+', ...})` para compatibilidade com ABI 32-bit do `msvcrt.dll` (`windows-x86`).
- **Verificação completa nos 6 alvos (todos compilados com `-j2` e testados em execução real):**
  - `linux-x64`: build completo + `eutest` 28/28 + TSan + ASan + 8 demos (`eui`/`euc`) ✅
  - `linux-x86`: build completo + Demos 01/04/05/06/07/08 + `t_thread_ffi.e` + `t_foreign_callback.e` + binário traduzido `demo05_x86` sob `qemu-i386` ✅
  - `linux-arm64` (**ARMv8**): build completo + Demos 01/04/05/06/07/08 + `t_thread_ffi.e` + `t_foreign_callback.e` + binário traduzido `demo05_arm64` sob `qemu-aarch64` ✅
  - `linux-arm` (**ARMv7**): build completo (sem necessidade de `-latomic` extra!) + Demos 01/04/05/06/07/08 + binário traduzido `demo05_arm` sob `qemu-arm` ✅
  - `windows-x64`: build completo + 14 suítes + Demos 01..09 (incl. Win32 GUI `--autotest`) via WSL2 `-batch` ✅
  - `windows-x86`: build completo + Demos 01/04/05/06/07/08/09 (incl. Win32 GUI 32-bit `--autotest`!) + `t_thread_ffi.e` + `t_foreign_callback.e` via WSL2 `-batch` ✅

### Fase 5A — Limpeza, Hardening do `.gitignore` & Novo `README.md` Público
- **Limpeza da árvore de trabalho:** removidos 4 diretórios órfãos `tests/build-*` e temporários em `/tmp/eu_*`; verificado zero arquivos `ex.err`/`unittest.*`/`*.o` soltos no repositório.
- **Hardening do `.gitignore`:** adicionadas regras explícitas para `source/Makefile`, `tests/build-*`, `tests/unittest.*`, `tests/*-translated`, `tests/*.exe`, `dist/`, `release/`, `*.o`, `*.obj`, `*.tmp`.
- **Documentação pública pronta para release:** [README.md](../../README.md) da raiz reescrito em inglês destacando todos os recursos de multithreading nativo (`std/thread.e`, `std/try.e`, FFI/auto-attach), exemplos rápidos, tabela dos 9 demos e guia de build/testes para Linux e Windows (preservando créditos ao OpenEuphoria e a licença original [LICENSE](../../LICENSE)). Sincronizados `project_docs/ai/CONTEXT.md` e `project_docs/human/README.md`.

### Fase 4D — Demo GUI Nativo Win32 API (`02ed1c32`) — **Fase 4 Concluída**
- Criado [demo/threads/09_win32_gui_threads.ex](../../demo/threads/09_win32_gui_threads.ex) usando Win32 API pura via `std/dll.e` (`user32.dll`, `kernel32.dll`, `gdi32.dll`, zero DLLs externas, layout portável de structs `WNDCLASSEXA` 80 bytes Win64 / 48 bytes Win32).
- Demonstra 4 workers OS paralelos calculando primos com barras de progresso em tempo real via `chan_send`/`chan_try_recv` + `SetTimer(50ms)`, cancelamento seguro, botão `"Ping UI"` provando responsividade da janela, cleanup no `WM_DESTROY` e modo `--autotest`.
- **Verificação:** aprovado em Linux (`ifdef not WINDOWS` aviso limpo), Windows x64 `eui.exe -batch --autotest` e executável nativo cross-traduzido `demo09_gui.exe --autotest` (`total_primes=1007`, `ui_pings=5`, 0 falhas).

### Fase 4C — Suíte Didática Progressiva de Demos em Inglês (`2e843ee8`)
- Reescrita e expansão de `demo/threads/` para uma trilha didática internacional completa com **8 demos progressivos em inglês** + [README.md](../../demo/threads/README.md):
  - `01_hello_threads.ex`, `02_mailbox_and_shared.ex`, `03_channels_pipeline.ex`, `04_error_isolation_and_try.ex`, `05_select_and_cond.ex`, `06_thread_pool_and_frozen.ex`, `07_hybrid_tasks_and_ffi.ex`, `08_stress_massive_threads.ex`.
- **Verificação:** **24/24 (100%)** aprovados em Linux `eui` (8/8), Linux `euc` (8/8) e Windows x64 `eui.exe -batch` (8/8).

### Fases 4A & 4B — Primitivas v2, Auto-Attach de Threads C Estrangeiras & `std/try.e` (`844e3463`)
- **Camada OS (`source/be_os_thread.h/.c`):** adicionados `eu_os_cond_timedwait()`, `eu_os_monotonic_now()`, `eu_os_rwlock_t` (`SRWLOCK` shared/exclusive no Windows e `pthread_rwlock_t` no Linux) e `eu_os_tls_key_t` (Win32 `FlsAlloc` / POSIX `pthread_key_create` com destrutor automático de saída de thread OS).
- **Novos opcodes (`335..347`) & runtime (`source/execute.h`, `source/be_thread.h/.c`, `source/be_machine.c`, `source/be_execute.c`, `source/be_runtime.c`):**
  - **Variáveis de condição (`cond_*`):** `cond_create`, `cond_wait`, `cond_timedwait`, `cond_signal`, `cond_broadcast`, `cond_destroy`.
  - **Multiplexação estilo Go (`chan_select`):** fila de *select waiters* sem *busy-wait* (ordem estrita `ch->lock → waiter->lock`), rotação justa de índice inicial, suporte a canais buffered/unbuffered, `SELECT_RECV`, `SELECT_SEND`, `SELECT_CLOSED` e `SELECT_TIMEOUT`.
  - **Sequences imutáveis zero-copy (`shared_freeze` / `frozen_*`):** arena plana `eu_msg_t` + registro protegido por `rwlock` para leituras paralelas sem contenção (`frozen_len`, `frozen_at` com suporte a caminhos aninhados `{i, j, ...}`, `frozen_slice`, `frozen_get`, `frozen_destroy`).
  - **Auto-attach de threads C estrangeiras (`ADR-009` v2):** `general_call_back()` anexa automaticamente qualquer thread OS externa (ex.: `pthread_create` / `CreateThread`), carrega snapshot atualizado do `CallBack()`, protege erros com `setjmp` isolado e libera toda a TLS automaticamente na saída da thread OS (`eui` + `euc`).
  - **Sincronização global de `routine_id()` no `eui` (`source/be_symtab.c`):** registro global protegido por mutex + `eu_symtab_sync_routines()` garantindo que workers/pools criados antes de `routine_id()` resolvam rotinas dinamicamente igual ao `euc` (`INS-031`).
- **Stdlib (`include/std/thread.e`, `include/std/try.e`):**
  - Adicionado `thread_pool` puro em Euphoria (`pool_create`, `pool_size`, `pool_submit`, `pool_submit_proc`, `pool_await`, `pool_map`, `pool_shutdown`).
  - Criada biblioteca bônus **Fase 4B** [include/std/try.e](../../include/std/try.e) (`TRY_OK`, `TRY_ERROR`, `try_call`, `try_proc`, `try_or`) com rollback natural de globais e zero código C extra.
- **6 novas suítes formais & verificação (100% verde):** `t_cond.e`, `t_chan_select.e`, `t_frozen.e`, `t_thread_pool.e`, `t_try.e`, `t_foreign_callback.e` — **Linux `eutest` 28/28 (100%, todas as 14 suítes)**, **TSan 6/6 (0 data races)**, **ASan 6/6 (0 erros de memória)**, **Windows x64 `eui.exe -batch` 6/6**, **Windows x64 `.exe` cross-traduzidos 6/6**, **Windows x86 `eu.a` OK**.
- **Lição operacional WSL2 (`AGENTS.md`, `INS-030`):** documentado limite de RAM da VM (`3.8 GiB` + `1 GiB` swap) e proibição de loops `gcc ... &` sem limite (usar `xargs -P 2` / `-j2`).

### Fase 3C — Suíte Formal de Testes, FFI Concorrente & Sanitizers (`595e5529`) — **Fase 3 MVP v1 Concluída**
- **8 suítes formais criadas em `tests/`:**
  - `tests/t_threads.e`: ciclo de vida (`suspended`/`auto_start`), retorno de `proc`/`func`, snapshot/isolamento de globais, threads aninhadas, `thread_join_all`, erros em `join` inválido/self/suspensa.
  - `tests/t_mailbox.e`: envio para thread suspensa (FIFO), resposta à `main` (`tid=0`), forwarding worker→worker, `thread_try_recv`, envio para tid encerrada/inválida.
  - `tests/t_shared.e`: `shared_create`/`get`/`set`/`add`/`destroy`, contenção 8 threads em inteiros (`16.000`), 4 threads em floats (`500.0`), promoção automática de overflow, sequences concorrentes, erro de `shared_add` em sequence.
  - `tests/t_channels.e`: canais buffered (`len`/`cap`/`try_send`/`try_recv`/drenagem pós-close), MPMC 4×4 (`2.000` itens com soma exata), unbuffered rendezvous (`cap=0`), `close` acordando sender bloqueado com `CHAN_CLOSED`.
  - `tests/t_mutex.e`: contenção `mutex_trylock` entre threads e operação não-atômica `get+set` protegida por mutex em 6 workers (`3.000` exatos).
  - `tests/t_thread_errors.e`: políticas `THREAD_CRASH_ISOLATE`/`ABORT`, divisão por zero e `crash()`, `THREAD_ERROR` e `thread_error(tid)` antes/depois do `join`, workers saudáveis + falhos em paralelo.
  - `tests/t_thread_tasks.e`: híbrido M:N com 4 OS threads rodando 2 `task_*` cooperativas cada em seu próprio agendador independente.
  - `tests/t_thread_ffi.e`: 6 workers concorrentes chamando `abs()` em `libc`/`msvcrt`, registrando `define_c_func` concorrentemente (`c_routine` em blocos fixos) e invocando callbacks síncronos via `qsort()` tanto criados na `main` quanto criados dentro de workers.
- **Correções descobertas pelos sanitizers (`595e5529`):**
  - `source/be_runtime.c`: adicionada macro `EU_NO_SANITIZE` (`no_sanitize("thread")` / `no_sanitize("address")` condicional) nos templates JIT `osx_cdecl_call_back`, `cdecl_call_back` e `call_back0..9`, impedindo que chamadas PC-relativas dos sanitizers quebrem após o `memcpy` na página executável (`INS-028`).
  - `source/be_machine.c:123`: corrigido bug real upstream 64-bit capturado pelo ASan (`global-buffer-overflow` em `eu_info()`): `extern eudouble eustart_time;` (16 bytes) alterado para `extern double eustart_time;` (8 bytes, idêntico a `be_runtime.c:125` e `current_time()`, `INS-029`).
- **Matriz de Verificação Completa (100% verde):**
  - **Linux `linux-x64` `eutest`:** **24/24 (100%)** (8 suítes de threads + 4 de regressão `t_tasks`, `t_io`, `t_regex`, `t_sequence`, interpretado e traduzido).
  - **Linux `linux-x64` ThreadSanitizer (`TSan`, `setarch x86_64 -R`):** **9/9 (0 data races, 0 deadlocks)** (8 suítes + `demo05` 2×16).
  - **Linux `linux-x64` AddressSanitizer (`ASan`):** **9/9 (0 buffer overflows, 0 UAF)** (8 suítes + `demo05` 2×16).
  - **Windows `windows-x64` `eui.exe -batch`:** **8/8 (100%)** (incluindo `t_thread_tasks.e` e `t_thread_ffi.e` com `msvcrt.dll` + callbacks `qsort`).
  - **Windows `windows-x64` `.exe` cross-traduzidos:** **8/8 (100%)** executados nativamente via WSL2.
  - **Windows `windows-x86`:** `eu.a` recompilado sem erros.

### Roadmap Atualizado — Demos Didáticos (EN), Demo GUI e Fase 5 (Limpeza + Release Multi-Arch)
- **Fase 4 expandida (`P4-3` e `P4-4`):** adicionada trilha didática de demos progressivos para a comunidade com comentários/documentação em inglês (revisando os demos atuais `01..05`) e demo prático de threads em ambiente GUI (ex.: `win32lib` ou alternativa a instalar).
- **Fase 5 adicionada (`P5-1`, `P5-2`, `P5-3`):** limpeza e reorganização final do repositório, verificação de viabilidade e compilação da matriz completa de 6 alvos (`linux-arm` ARMv7, `linux-arm64` ARMv8, `linux-x86`, `linux-x64`, `windows-x86`, `windows-x64` — todos já suportados por `source/build.mak` e CI) e publicação do release oficial no GitHub (`INS-027`).

### Demo 05 — Stress Test Massivo de Threads (`demo/threads/05_stress_massive_threads.ex`)
- Criado o demo configurável `05_stress_massive_threads.ex` com 3 estágios de carga: rajada massiva de threads em ondas (padrão 5×32 = 160 threads, sobrescrevível via CLI `[ondas] [threads_por_onda]`), tempestade de canal/mailbox com 32 threads simultâneas e 16.000 mensagens verificadas por checksum exato, e 16 threads mistas testando isolamento concorrente de falhas.
- **Verificação:** aprovado em Linux `eui` (208 threads em `0.310s`), Linux `euc` (208 threads em `0.110s` e 548 threads em `0.170s` / ~4.545 threads/s / 320k msgs/s), Windows x64 `eui.exe -batch` e Windows x64 `demo05.exe` cross-traduzido (208 threads em `0.100s` / ~4.324 threads/s / ~551k msgs/s), **0 falhas**.

### Fase 3B — Implementação do Motor Nativo de Multithreading (`eui` + `euc`), `std/thread.e` & Demos (`b798b4c0`)
- **Núcleo de Threading (`source/be_thread.h/.c`):**
  - Transporte neutro `eu_msg_t` em heap CRT puro (`#undef malloc/free/realloc` no Windows para evitar conflito com `HeapAlloc`/`HeapReAlloc` de `global.h`).
  - Ciclo de vida `thread_*` (`create`, `start`, `join`, `join_all`, `self`, `status`, `error`, `list`, `yield`, `sleep`, `cpu_count`, `crash_policy`) + **mailbox embutida** por thread (`thread_send`, `thread_recv`, `thread_try_recv`, inclusive na `main` `tid = 0`).
  - **Variáveis compartilhadas** `shared_*` (`create`, `get`, `set`, `add` atômico com promoção automática de overflow para double, `destroy`) com fast-path escalar sem alocação.
  - **Canais estilo Go** `chan_*` (buffered FIFO ring buffer e unbuffered rendezvous síncrono, `send`, `try_send`, `recv`, `try_recv`, `close`, `is_closed`, `len`, `cap`, `destroy`) e **mutexes** `mutex_*` protegidos por refcount atômico.
  - **Isolamento de erros** via `_Thread_local jmp_buf` em `CleanUpError_va` (`be_rterror.c`) e `SimpleRTFatal` (`be_runtime.c`), mais guarda de saída da `main` com threads `THREAD_RUNNING` (`stderr` + `ex.err` diagnóstico + `_exit(1)`).
  - Guarda explícita `eu_thread_is_attached()` contra callbacks vindos de threads C estrangeiras (`ADR-009`).
- **Opcodes & Stdlib (`source/execute.h`, `source/be_machine.c`, `include/std/thread.e`):**
  - Faixa realocada para **`300..334`** (evitando conflito com `case 200:`/`201:` pré-existentes no upstream `be_machine.c`).
  - Biblioteca padrão completa [include/std/thread.e](../../include/std/thread.e) implementada.
- **Interpretador `eui` (`source/be_execute.h/.c`, `source/be_symtab.h/.c`):**
  - Estado da VM e `e_routine[]` migrados para `EU_TLS`; template imutável de IL capturado em `symtab_set_pointers()` (mantendo `fe.lit` vivo); `analyze_switch()` reescrito em C puro sem callback ao frontend `std/map`; `CallBack()`/`general_call_back()` resolvendo rotinas via `symtab_index` imutável.
- **Tradutor `euc` (`source/compile.e`, `source/c_decl.e`, `source/symtab.e`, `include/euphoria.h`, `source/be_decompress.c`):**
  - Variáveis de arquivo/módulo, literais, `_0switches`, scratch vars e `string_ptr` emitidos como `EU_TLS`; hooks `_0tls_pack`/`_0tls_unpack`/`_0tls_cleanup` gerados via `eu_tls_*_slots()`; campo `kind` em `struct routine_list` para distinguir `PROC`/`FUNC`/`TYPE`.
- **Tasks Cooperativas no Linux (`source/be_task.h/.c`) & Console (`source/be_w.c`, `source/be_runtime.c`):**
  - Tasks cooperativas traduzidas no Linux migradas de `pthread_create` para **fibers POSIX `<ucontext.h>`** na mesma thread OS (compartilhando `EU_TLS`, eliminando `pthread_cancel` upstream e espelhando Win32 Fibers).
  - Corrigida corrida em `EPrintf()`/`flush_screen()` com `EU_TLS must_flush` e mutex de console.
- **Demos manuais criados (`demo/threads/`):** `01_hello_threads.ex`, `02_mailbox_and_shared.ex`, `03_channels_workers.ex`, `04_error_isolation.ex` e `README.md`.
- **Verificação multiplataforma:**
  - **Linux `linux-x64`:** 4/4 demos aprovados em **`eui`** e **`euc`** + stress 5x + teste de saída com thread pendente (`ex.err`, exit 1) + regressão `eutest` (`t_tasks`, `t_io`, `t_regex`, `t_sequence`): **8/8 (100%)**.
  - **Windows `windows-x64`:** build completo (`eu.a`, `eub`, `eui`, `euc`); 4/4 demos aprovados via **`eui.exe -batch`** E **4/4 executáveis `.exe` cross-traduzidos** rodando no Windows via WSL2!
  - **Windows `windows-x86`:** `eu.a` compilado sem erros.

### Fase 3A — Hardening Thread-Safe do Runtime Base & Camada `be_os_thread` (`1878b8a1`)
- **Camada OS multiplataforma (`source/be_os_thread.h/.c`, `source/global.h`, `source/Makefile.gnu`):** implementados `EU_TLS` (`_Thread_local`), `eu_os_mutex_t` (`pthread_mutex_t` no Linux / `SRWLOCK` no Windows com `-D_WIN32_WINNT=0x0600`), `eu_os_cond_t` (`pthread_cond_t` / `CONDITION_VARIABLE`), `eu_os_thread_t` (`pthread_t` / `_beginthreadex`), `eu_os_yield`, `eu_os_sleep`, `eu_os_cpu_count` e `eu_os_localtime`.
- **Alocador & Memória (`source/be_alloc.h/.c`):** `d_list`, `double_blocks`, `freeblk_list[14]`, `pool_map`, `cache_size` e `low_on_space` convertidos para `EU_TLS` + adicionados `eu_alloc_thread_init()` e `eu_alloc_thread_cleanup()`.
- **Runtime, Slices, I/O & Console (`include/euphoria.h`, `source/be_runtime.h/.c`, `source/be_w.h/.c`):**
  - Corrigido bug em `RHS_Slice()` que escrevia sentinela `NOVALUE` em sequences compartilhadas (`ref > 1`).
  - Convertidos para `EU_TLS`: `rhs_slice_target`, `assign_slice_seq`, `insert_pos`, caches `last_r/w_file_no/ptr`, PRNG (`seed1`/`seed2`/`rand_was_set`), `hsieh_tempstr`, estado `print_*` e buffer `collect` do `sprintf`.
  - Protegidos com mutex: tabela `user_file[]` (com invalidação atômica `eu_file_epoch`), `DeleteRoutine()`, `expand_tabs()` e `show_console()` no Windows (corrigido auto-deadlock reentrante `show_console()` → `NewConfig(2)`).
  - Adicionados protótipos `cleanup_double` e `cleanup_sequence` em `include/euphoria.h` (GCC 14).
- **Tasks Cooperativas por Thread (`source/be_task.h/.c`):** estado do agendador isolado em `struct eu_task_sched` via `EU_TLS` (cada OS thread executa suas próprias `task_*`) + corrigido UB upstream no `InitTask()` Linux (`pthread_mutex_lock(&task_mutex)`).
- **FFI, Callbacks & Sockets (`source/be_machine.h/.c`, `source/be_callc.c`, `source/be_socket.c`):**
  - `TempBuff` convertido para `EU_TLS`.
  - `c_routine` migrado para blocos fixos de 256 entradas (`c_routine_chunks[4096]`) com leitura lock-free em `call_c()`.
  - `open_dll_list`, `crash_list` e alocação JIT em `CallBack()` protegidos com mutex; `call_back_arg1..9` migrados para a stack C.
  - `be_socket.c`: inicialização Winsock sincronizada via `eu_sock_init_mutex` + flag atômica `eusock_wsa_ready`; resolvedores POSIX protegidos com `eu_sock_resolver_mutex` e `inet_ntoa()` substituído por conversão lock-free.
- **Build (`source/Makefile.gnu`):** corrigida race condition paralela no alvo `backend` em MinGW (`eub.exe`/`eubw.exe` disparando `backendsource` em duplicidade).
- **Verificação multiplataforma:**
  - **Linux `linux-x64`:** build completo (`eu.a`, `eui`, `eub`, `euc`); `eutest` em `t_tasks.e`, `t_regex.e`, `t_io.e`, `t_sequence.e`, `t_rand.e`, `t_hash.e`, `t_datetime.e`, `t_socket.e` (interpretado + traduzido): **16/16 (100%)**.
  - **Windows `windows-x64`:** build completo (`eu.a`, `eub.exe`, `eubw.exe`, `eui.exe`, `euiw.exe`, `euc.exe`); 7 suítes via `eui.exe -batch` aprovadas (1.211 asserções, 0 falhas) + executável cross-traduzido `p3a_win64.exe` validado via WSL2 sem deadlock.
  - **Windows `windows-x86`:** `eu.a` compilado sem erros.

## 2026-12-13

### Fase 2 — Atualização da Spec para Opção C + `shared_add` e Contrato de C FFI/Callbacks
- **Opção C adotada na SPEC (`ADR-006` atualizado):** MVP v1 agora inclui mailbox direta por thread (`thread_send`, `thread_recv`, `thread_try_recv`) e variáveis compartilhadas seguras (`shared_create`, `shared_get`, `shared_set`, `shared_add`, `shared_destroy`) junto com `chan_*` e `mutex_*` (faixa `M_*` `200..234`).
- **Contrato de C FFI & Callbacks adicionado (`ADR-009`, Seção 6 de `SPEC_PHASE2.md`):** `c_routine` em blocos fixos lock-free, `open_dll_list`/`CallBack()` sob mutex sem revogar `RX`, `call_back_arg1..9` na stack C, resolução determinística via `symtab_index` no `eui`, suporte completo a callbacks síncronos em qualquer thread Euphoria na v1 e guarda explícita `eu_thread_is_attached()` contra threads C estrangeiras (auto-attach na v2).

### Fase 2 — Especificação Técnica & API (MVP v1) Elaborada para Revisão
- **Arquitetura aprovada pelo usuário:** Modelo Híbrido 3 (`ADR-004` e `ADR-005` aceitos).
- **Decisões de API fechadas (`ADR-006`, `ADR-007`, `ADR-008`):**
  - Biblioteca padrão `include std/thread.e` apoiada em `machine_func`/`machine_proc` (faixa `M_*` `200..226`).
  - `thread_create(rid, args, auto_start = 0)` cria suspensa por padrão com 3º parâmetro opcional para início imediato + `thread_start(tid)`.
  - Captura isolada de erro fatal por thread filha via `_Thread_local jmp_buf` (`THREAD_CRASH_ISOLATE` padrão, configurável para `THREAD_CRASH_ABORT`).
  - Ao encerrar a `main` com threads filhas ainda ativas (`THREAD_RUNNING`), emitir alerta no `stderr`, gravar `ex.err` detalhado e encerrar imediatamente.
  - Escopo MVP v1: `thread_*`, `chan_*` e `mutex_*`.
  - Transporte neutro `eu_msg_t` em heap de sistema (`malloc`/`free`) para eliminar ponteiros cruzados entre slabs `_Thread_local`.
- **Especificação publicada:** [SPEC_PHASE2.md](./SPEC_PHASE2.md) e [SPEC_PHASE2.json](../ai/SPEC_PHASE2.json), aguardando revisão do usuário antes da Fase 3.

### Fase 1 — Auditoria Profunda & Relatório de Viabilidade Concluídos
- **Auditoria completa do código-fonte:** mapeados com linhas exatas `be_task.c/h`, `object.h`, `execute.h`, `symtab.h`, `be_alloc.c/h`, `be_execute.c`, `be_symtab.c`, `be_runtime.c`, `be_rterror.c`, `be_machine.c`, `compile.e`, `c_decl.e`, `include/euphoria.h`, `be_callc.c`, `be_w.c`, `be_socket.c` e `be_pcre.c`.
- **Validação empírica multiplataforma:** confirmado suporte nativo a `_Thread_local`, `<stdatomic.h>`, `pthreads` (Linux) e Win32 `_beginthreadex`/`SRWLOCK`/`CONDITION_VARIABLE` (`-D_WIN32_WINNT=0x0600 -static`) em Linux x64, Windows x64 e Windows x86 com zero DLLs externas.
- **Relatório de Viabilidade produzido:** [FEASIBILITY_REPORT.md](./FEASIBILITY_REPORT.md) + ADRs (`ADR-004`, `ADR-005`) recomendando o **Modelo Híbrido (Threads 1:1 com Heaps/Globais Isolados + Snapshot no Spawn + Canais estilo Go + Tasks Cooperativas por Thread)**.
- **Documentação AI sincronizada:** `STRUCTURES.md`, `INSIGHTS.md` (`INS-009`..`INS-018`), `DECISIONS.md`, `STATE.json`, `ROADMAP.json` e `CHANGELOG.jsonl`.

### Compilação Baseline Linux & Windows (Fase 0 Concluída)
- **Toolchains instalados e verificados:** `gcc 14.2.0`, `GNU Make 4.4.1`, `ccache 4.11.2`, `x86_64-w64-mingw32-gcc 14-win32`, `i686-w64-mingw32-gcc 14-win32`, `windres 2.44`, `zip`, `wget`.
- **Correções GCC 14 (`0b9e2ea2`):**
  - `source/be_pcre.c`: corrigido cast de `(struct real_pcre *)` para `(pcre *) (uintptr_t)` em `compile_pcre()`.
  - `source/be_rterror.c`: adicionado cast explícito `(symtab_ptr)` em `LookBackForSubscriptSymbol()`.
  - `source/compile.e`: emitida declaração `extern void init_literalN();` e retorno `void` nas funções divididas `init_literalN()` geradas pelo tradutor `euc`.
- **Build Linux `linux-x64` validado:** compilados `eu.a`, `eudbg.a`, `euso.a`, `eusodbg.a`, `eub`, `eui`, `euc`, `eubind`, `eucoverage`, `eudis`, `eudist`, `eushroud`, `eutest`. Testes `t_tasks.e` e `t_regex.e` executados via `eutest` tanto interpretados quanto traduzidos: **4/4 (100% sucesso)**.
- **Cross-compile Windows `windows-x64` validado:** compilados `eu.a`, `eub.exe`, `eubw.exe`, `eui.exe`, `euiw.exe`, `euc.exe`, `eubind.exe`, `eucoverage.exe`, `eudis.exe`, `eudist.exe`, `eushroud.exe`, `eutest.exe`. Executados diretamente via WSL2 interop usando `-batch`: `t_tasks.e` (**2/2**), `t_regex.e` (**116/116**), e cross-tradução `euc` Linux → executável Windows x64 (`ver_win64.exe`) executada com `platform=2`.
- **Cross-compile Windows `windows-x86` validado:** runtime `eu.a` (32-bit) compilado sem erros via `i686-w64-mingw32-gcc`.
- **Regra operacional permanente adicionada (`AGENTS.md`):** sempre utilizar a switch `-batch` (e `</dev/null`) ao executar binários Windows do Euphoria para evitar pausa interativa *"press any key"*.
- **Política Git atualizada (`AGENTS.md`):** além de commits automáticos, realizar `git push` automaticamente após cada commit.

### Setup Inicial, Git, Bootstrap e Documentação Dual
- **Repositório clonado:** `https://github.com/xfox26/threaded_euphoria` em `/home/doug/threadEU` (base upstream `fdac8fd9`).
- **Git configurado:** `user.name = "Douglas Pereira"`, `user.email = "xfox26@gmail.com"` (local e global).
- **Bootstrap Euphoria instalado:** OpenEuphoria `4.1.0` Linux x64 instalado em `~/.local/opt/euphoria-4.1.0-Linux-x64` com symlinks em `~/.local/bin` e `eu.cfg` corrigido para o caminho local; verificado com execução de script teste (`EUI_BOOTSTRAP_OK`).
- **Configuração permanente para IAs criada:** `AGENTS.md` na raiz do repositório (com symlinks `GEMINI.md` e `CLAUDE.md`) estabelecendo regras de commits automáticos, documentação dual e validação cross-platform.
- **Documentação dual criada:** pastas `project_docs/human/` (português, leitura humana) e `project_docs/ai/` (estruturada para agentes de IA).
- **Pendente para concluir Fase 0:** instalação via `sudo apt-get` de `build-essential`, `ccache`, `mingw-w64` (x64/x86), `zip` e `wget`, seguida dos testes de compilação baseline Linux e Windows.
