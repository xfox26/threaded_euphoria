# Roadmap — Threaded Euphoria

## Visão Geral das Fases

### Fase 0 — Setup do Ambiente, Documentação e Baseline Build *(Concluída)*
- [x] Clonar fork `https://github.com/xfox26/threaded_euphoria`
- [x] Configurar identidade Git (`Douglas Pereira <xfox26@gmail.com>`)
- [x] Instalar bootstrap OpenEuphoria 4.1.0 (Linux x64) em espaço de usuário
- [x] Criar estrutura de documentação dual (`project_docs/human/` e `project_docs/ai/`)
- [x] Configurar regras permanentes do projeto (`AGENTS.md`, `GEMINI.md`, `CLAUDE.md`)
- [x] Instalar compiladores Linux (`build-essential`, `ccache`) e Windows cross-compile (`mingw-w64`, `zip`, `wget`)
- [x] Corrigir compatibilidade com GCC 14 (`be_pcre.c`, `be_rterror.c`, `compile.e` — commit `0b9e2ea2`)
- [x] Validar compilação baseline Linux (`linux-x64`) + testes `t_tasks.e` e `t_regex.e` (interpretado e traduzido: 100%)
- [x] Validar cross-compilação baseline Windows (`windows-x64` completo + `windows-x86` runtime) + execução real via WSL2 com `-batch`

### Fase 1 — Análise Profunda de Viabilidade & Arquitetura *(Concluída e Aprovada)*
- [x] Mapear toda a implementação atual de `tasks` cooperativas (`be_task.c`, `be_task.h`, opcodes, `compile.e`, `parser.e`)
- [x] Auditar estado global da VM interpretada (`be_execute.c`, `be_runtime.c`, `be_machine.c`, `be_symtab.c`, `be_rterror.c`)
- [x] Auditar modelo de memória e reference counting (`object.h`, `be_alloc.c`, `Ref`/`DeRef`, cache de doubles `d_list`, copy-on-write em sequences e bug `RHS_Slice`)
- [x] Auditar tradutor Euphoria-to-C (`compile.e`, `c_decl.e`, `include/euphoria.h`) e subsistemas FFI/I/O (`be_callc.c`, `be_w.c`, `be_socket.c`, `be_pcre.c`)
- [x] Validar empiricamente `_Thread_local` + `pthreads` (Linux) e Win32 `_beginthreadex`/`SRWLOCK`/`CONDITION_VARIABLE` (`-static`, Win64 + Win32)
- [x] Comparar modelos arquiteturais (1:1 compartilhado vs Go M:N vs Híbrido Isolado+Canais) e produzir [FEASIBILITY_REPORT.md](./FEASIBILITY_REPORT.md) + ADRs (`ADR-004`, `ADR-005`)

### Fase 2 — Especificação da API e Design Técnico *(Concluída — Opção C + `shared_add` & Contrato FFI)*
- [x] Fechar decisões de design com o usuário (`std/thread.e` via `machine_func`, `thread_create(rid, args, auto_start=0)`, captura isolada de erros via `setjmp`, alerta + `ex.err` na saída da `main` com threads pendentes, escopo MVP v1 **Opção C + `shared_add`**: `thread_*` + mailbox + `shared_*` + `chan_*` + `mutex_*`)
- [x] Especificar API pública completa, constantes, opcodes `M_*` (`200..234`) e contrato de C FFI/callbacks em [SPEC_PHASE2.md](./SPEC_PHASE2.md) e [SPEC_PHASE2.json](../ai/SPEC_PHASE2.json)
- [x] Especificar `be_os_thread.h/.c`, `be_thread.h/.c`, protocolo neutro `eu_msg_t` (`ADR-008`), contrato FFI/callbacks (`ADR-009`) e isolamento TLS em `eui` e `euc`

### Fase 3 — Implementação Incremental & Verificação *(Concluída — MVP v1 Validado)*
- [x] **3A — Hardening Thread-Safe do Runtime Base (`1878b8a1`):** `be_os_thread.h/.c`, TLS em alocador (`d_list`, `freeblk_list` + cleanup de thread), `be_w.c` (`collect`), `TempBuff`, `hsieh_tempstr`, `print_*`, `seed1/2`, `rhs_slice_target`, `assign_slice_seq`, `be_task.c`; fix `RHS_Slice`, `localtime_r`/`localtime_s`, locks em `user_file[]`, `be_socket.c`, `open_dll_list`, `c_routine` em blocos fixos, `CallBack()` JIT + `call_back_arg1..9` na stack; validado em Linux x64, Windows x64 (`-batch` + `.exe` traduzido) e Windows x86
- [x] **3B — Core Threads, Mailbox, Shared, Canais, Mutexes & Demos (`b798b4c0`):** `be_thread.h/.c` (`eu_msg_t`, `thread_*` + mailbox, `shared_*` + `shared_add`, `chan_*`, `mutex_*`, `setjmp` erro isolado, `Cleanup` alerta+`ex.err`), opcodes `300..334`, `include/std/thread.e`, globais `EU_TLS` + hooks no `euc`, clone de `fe.st` + `analyze_switch` puro em C no `eui`, fibers POSIX `<ucontext.h>` para `task_*` traduzidas no Linux e 5 demos manuais em `demo/threads/` validados em Linux e Windows (`eui` + `euc`)
- [x] **3C — Suíte de Testes, FFI Concorrente & Sanitizers (`595e5529`):** 8 suítes formais (`t_threads.e`, `t_mailbox.e`, `t_shared.e`, `t_channels.e`, `t_mutex.e`, `t_thread_errors.e`, `t_thread_tasks.e`, `t_thread_ffi.e`) aprovadas em **Linux `eutest` 24/24 (100%)** (8 threads + 4 regressão, `eui` + `euc`), **TSan 9/9 (0 data races)**, **ASan 9/9 (0 erros de memória)**, **Windows x64 `eui.exe -batch` 8/8** e **Windows x64 `.exe` cross-traduzidos 8/8**; corrigido `EU_NO_SANITIZE` nos templates JIT `call_back0..9` e bug upstream `eustart_time` (`double` vs `eudouble`) em `be_machine.c`

### Fase 4 — Expansão v2, Bônus & Demos para a Comunidade *(Concluída)*
- [x] **4A — Primitivas v2 (`844e3463`):** `cond_*` (`create`, `wait`, `timedwait`, `signal`, `broadcast`, `destroy`), `chan_select()` com timeout/justiça/buffered/unbuffered/close, `thread_pool` (`pool_create`, `pool_submit`, `pool_submit_proc`, `pool_await`, `pool_map`, `pool_shutdown`), `shared_freeze(seq)` zero-copy somente-leitura (`frozen_len`, `frozen_at`, `frozen_slice`, `frozen_get`, `frozen_destroy` com `rwlock` paralelo), sincronização global de `routine_id()` no `eui` e *auto-attach* completo para callbacks vindos de threads C estrangeiras (`pthread_key_create` / Win32 `FlsAlloc`) — opcodes `335..347`
- [x] **4B — Bônus (`std/try.e` — `844e3463`):** biblioteca-atalho pura em Euphoria (`TRY_OK`, `TRY_ERROR`, `try_call`, `try_proc`, `try_or`) sobre `thread_create(..., 1)` + `thread_join()` oferecendo isolamento de erros estilo `try/catch` com rollback natural de globais (zero código C extra)
- [x] **4C — Suíte Didática de Demos para a Comunidade em Inglês (`2e843ee8`):** 8 demos progressivos (`demo/threads/01_hello_threads.ex` até `08_stress_massive_threads.ex`) + `README.md` em inglês cobrindo do básico ao avançado (`eui` 8/8, `euc` 8/8, Windows x64 `eui.exe -batch` 8/8)
- [x] **4D — Demo de Threads em Ambiente GUI (`02ed1c32`):** `demo/threads/09_win32_gui_threads.ex` usando Win32 API nativa via `std/dll.e` (`user32.dll`/`kernel32.dll`/`gdi32.dll`, layout portável Win64 e Win32, zero DLLs externas), 4 workers paralelos comunicando progresso via `chan_send`/`chan_try_recv` + `SetTimer`, cancelamento e botão `"Ping UI"` de responsividade — validado no Windows x64 (`eui.exe -batch --autotest` e `.exe` cross-traduzido: `1007` primos, `5` UI pings)

### Fase 5 — Limpeza, Matriz Multi-Arquitetura & Release Oficial no GitHub *(Concluída — Release `v4.2.0-threaded.1` Publicado!)*
- [x] **5A — Limpeza e Reorganização do Repositório (`413d28e2`):** removidos diretórios temporários órfãos (`tests/build-*`, `/tmp/eu_*`), reforçado `.gitignore` (testes/artefatos/dist/release), reescrito [README.md](../../README.md) público da raiz em inglês para o **Threaded Euphoria** e atualizados `CONTEXT.md` e `project_docs/human/README.md`
- [x] **5B — Viabilidade e Validação de Builds Multi-Arquitetura (6/6 alvos aprovados — `45c0eb2d`):** cross-compilação completa + smoke-tests reais (`qemu-user` / WSL2) aprovados em **todas as 6 plataformas**:
  - **Linux:** `linux-arm` (**ARMv7** / `arm-linux-gnueabihf` + `qemu-arm`), `linux-arm64` (**ARMv8** / `aarch64-linux-gnu` + `qemu-aarch64`), `linux-x86` (`i686-linux-gnu` + `qemu-i386`) e `linux-x64` (nativo)
  - **Windows:** `windows-x86` (`i686-w64-mingw32` + WSL2 `-batch`, incl. Demo 09 Win32 GUI 32-bit!) e `windows-x64` (`x86_64-w64-mingw32` + WSL2 `-batch`)
  - *(Correções multi-arch upstream implementadas: trampolim nativo AArch64 de 88 bytes em `be_machine.c`, callback `general_ptr_magic` PIE-safe em 32-bit `__unix` + `__builtin___clear_cache`, conflito `strlcpy` glibc 2.38+ em ARMv7 em `be_alloc.h`, e cdecl `'+'` em `qsort` no Demo 07)*
- [x] **5C — Empacotamento & Release Oficial no GitHub (`v4.2.0-threaded.1`):** gerados 6 pacotes portáveis out-of-the-box (`.tar.gz` / `.zip` com `bin/eu.cfg` relativo, binários stripados, `include/`, `demo/threads/01..09`, `README.md`, `LICENSE` + `SHA256SUMS.txt`), todos os 6 descompactados e smoke-testados com sucesso, e publicados em https://github.com/xfox26/threaded_euphoria/releases/tag/v4.2.0-threaded.1

### Pós-Release — Documentação & Tutoriais Modernos *(Concluída)*
- [x] **Revisão Geral da Documentação (Euphoria MT 1.0.0):** migração 100% Creole → GFM Markdown + GitHub Alerts em todos os 62 módulos `include/`, 98 built-ins, 35 guias/referências e 7 man pages; novo gerador unificado `tools/build_docs.py` (HTML 3 colunas, busca `Ctrl+K`, `docs-index.json`, `llms.txt`, `print.html`, PDF) + `tools/build_bundle_docs.py`; remoção de 52 arquivos legados (`eudoc`/`creole`); e handoff `project_docs/EUMT_LSP_DOCS_HANDOFF.md`
