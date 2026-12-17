# Notas Arquiteturais — OpenEuphoria & Threading

> Mapeamento técnico consolidado após a auditoria completa da **Fase 1** (`source/*.c`, `source/*.h`, `source/*.e`, `include/euphoria.h`). Para a comparação de modelos e recomendação arquitetural completa, veja **[FEASIBILITY_REPORT.md](./FEASIBILITY_REPORT.md)**.

## 1. Visão Macro das Duas Camadas

1. **Frontend & Tradutor (escrito em Euphoria — `source/*.e`, `source/*.ex`):**
   - `parser.e`, `scanner.e`, `symtab.e`, `emit.e`, `il.e`: gera IL (Intermediate Language) com índices na tabela de símbolos.
   - `compile.e`, `c_decl.e`, `c_out.e`, `buildsys.e`: tradutor `euc` gera `.c` ligados contra `eu.a` + `include/euphoria.h`.
   - `DeclareFileVars()` (`c_decl.e:786-822`) emite variáveis de módulo/globais como variáveis C globais; `GenerateUserRoutines()` (`c_decl.e:1622-1710`) emite parâmetros, privadas e temporários como **variáveis locais na pilha C**.

2. **Backend / Runtime (escrito em C — `source/be_*.c`, `source/be_*.h`):**
   - `be_execute.c`: VM interpretada com computed-goto (`do_exec`), onde operandos apontam diretamente para `&fe.st[idx].obj` (**sem frame pointer**). Possui 5 instruções de bytecode automodificável (`L_ASSIGN_OP_SUBS`, `L_ASSIGN_OP_SLICE`, `L_GLOBAL_INIT_CHECK`, `L_FOR`/`L_FOR_I`, `L_SWITCH_RT`).
   - `be_task.c`: no interpretador troca `expr_stack`/`tpc` e salva/restaura `private_block` em `fe.st`; no tradutor (`ERUNTIME`) usa `pthread_create` + mutex/condvar serializado no Linux e Win32 Fibers no Windows.
   - `be_alloc.c`: Linux usa `ESIMPLE_MALLOC` (`malloc`/`free`) exceto `NewDouble`/`FreeD`, que usam a free-list global não-sincronizada `d_list` em **todas** as plataformas; Windows usa `MANAGED_MEM` (14 free-lists globais sobre `HeapAlloc`).
   - `be_runtime.c`: COW baseado em `ref == 1` (`UNIQUE`), `de_reference` iterativo por pointer-reversal, bug de mutação temporária de sentinela em `RHS_Slice` (`be_runtime.c:3466-3481`), e globais quentes (`rhs_slice_target`, `assign_slice_seq`, `user_file[]`, `last_*_file_*`, `hsieh_tempstr`, `print_*`, `seed1`/`seed2`).
   - `be_w.c`: buffer global `collect` para `sprintf` (`be_w.c:73,964-987`) e `expanded_string` para console.
   - `be_machine.c` / `be_callc.c`: `TempBuff[1040]`, tabelas dinâmicas `open_dll_list` e `c_routine[]` sem lock, `CallBack()` com alocação JIT RWX/RX sem lock e slots globais `call_back_arg1..9`.
   - `be_socket.c`: inicialização lazy não-sincronizada de 26 ponteiros Winsock no Windows e chamadas POSIX não-reentrantes (`gethostbyname`, `getservbyname`, `inet_ntoa`).
   - `be_pcre.c`: livre de globais mutáveis próprios; depende apenas do alocador e refcounting seguros.

## 2. Decisão Arquitetural Proposta (Resumo)

- **Modelo Híbrido (ADR-004):** Threads OS 1:1 (`pthreads` + Win32 `_beginthreadex`/`SRWLOCK`/`CONDITION_VARIABLE`) com **heaps e globais isolados via `_Thread_local`**, snapshot/clone de globais na criação da thread (preservando `std/*.e`), **Canais estilo Go (`chan_*`)** com deep-copy rápido em C, primitivas seguras (`shared_var`, `mutex`, `cond`, `atomic`), e **`task_*` cooperativas independentes por thread**.
- **Validação empírica já realizada (ADR-005):** `_Thread_local` + `SRWLOCK` + `CONDITION_VARIABLE` + `_beginthreadex` validados em `linux-x64`, `windows-x64` (`-static`) e `windows-x86` (`-static`) com zero dependências de DLL externas.


---

## Notas de Diagnóstico de Performance & Bugs Upstream Catalogados (2026-12-16)

Durante a investigação de performance com o `thread-bench` (`OldBin 4.1.0` vs `NewBin 4.2.0`), foram mapeadas 5 frentes de otimização e catalogados os seguintes bugs upstream herdados do OpenEuphoria 4.2.0 para acompanhamento:

1. **Corrigidos no Passo 1 (`INS-038` / `INS-039`):**
   - Regressões `793ba705` (desativação global de `TYPE_INTEGER` e `emit.e:IsInteger()`) e `eba00e97` (`if 0 and` em `compile.e:2066`) substituídas por rastreamento seletivo de `S_HAS_DELETE` no `euc`, bounds do target (`TMININT`/`TMAXINT`) em `FoldInteger()`, e guardas `unlikely` nos 13 opcodes `*_I` do `be_execute.c`.
   - `source/keylist.e:166-167`: `delete_routine` (`E_PURE`) e `delete` (`E_OTHER_EFFECT`) corrigidos para `E_ALL_EFFECT`, evitando *constant propagation* incorreto sobre globais alteradas por destructors.
2. **Backlog de bugs upstream catalogados para análise/correção futura (`INS-039`):**
   - **`inline.e` + `compile.e` (inlining de retorno com `delete_routine` em construtor `{...}`):** quando uma função que retorna `delete_routine(...)` é inlined diretamente em `{fn()}`, a variável privada sintetizada (`_fn_inlined_...`) recebe `RefDS` sem um `DeRef` correspondente na saída da rotina hospedeira (vazando 1 referência até o encerramento do processo).
   - **`compile.e:opFOR` + `FinalDeRef` (limite `for` com `d_ptr` destructor):** quando o limite do loop `for` permanece um `d_ptr` com `cleanup != 0`, o temporário de limite recebe `Ref`, mas `FinalDeRef()` ignora símbolos `is_temp(sym)`, vazando 1 referência.
3. **Status dos passos planejados de otimização (execução incremental):**
   - **Passo 1 (CONCLUÍDO — `f3d06631`):** Correção das regressões upstream `793ba705` e `eba00e97` (`INS-038`/`INS-039`).
   - **Passo 2 (CONCLUÍDO — `a146cb8f`, `ADR-010` / `INS-040`):** Consolidação de todas as 56 variáveis `EU_TLS` do runtime em `eu_rt_tls_t` (`source/be_tls.h/.c` + `include/euphoria.h`) com leitura `EU_ALWAYS_INLINE` do slot TEB no Windows (`%gs:0x1480` Win64 / `%fs:0xE10` Win86) e `new_dbl_block` `noinline, cold` — **0** `emutls` em `eu.a` (Win64/Win86).
   - **Passo 3 (CONCLUÍDO — `833ec70e`, `INS-041`):** `do_exec` com cache único `_eu_tls` no Windows (**276 → 1** leituras TEB) + troca de `-Os` para `-O2 -DNDEBUG` em `source/Makefile.gnu` e `-fno-gcse -fno-crossjumping` em `be_execute.c` (**1 → 357/364/407** `jmp *` indiretos e **0** asserts/spills x87 em `NewDouble`).
   - **Passo 4 (CONCLUÍDO — `d715e5e9`, `ADR-011` / `INS-042`):** Todas as globais de módulo, `_0switches` e literais do `euc` consolidados em `struct _0eu_globals_t` contígua (`EU_RT_PUB->f_user_globals` no Windows; `_Thread_local` único no POSIX), hooks `eu_tls_*_array` (sem arrays gigantes na pilha) e eliminação das 12 *scratch globals* `EU_TLS` como variáveis locais de bloco C. **0** `__emutls_get_address` em `eu.a`, `eui.exe`, `euc.exe`, `eub.exe` e executáveis traduzidos.
   - **Passo 5 (CONCLUÍDO — `INS-043`):** Caminho rápido inline em `general_call_back` (sem `jmp_buf`/`setjmp`/chamadas cross-TU), `eu_c_routine_count` inline em `be_machine.h`, cache de `_tls` em `task_yield`/`scheduler`/`run_task`, auditoria estática `audit_perf_symbols.sh` (**30/30 PASS**), sonda `ST-08`, TSan/ASan **10/10 PASS** e matriz oficial `thread-bench` (`-29.6%` Win64 `eui`, `-19.8%` Linux `eui`, `-11.8%` Win86 `eui`, `-4.3%` Linux `euc`).
4. **Oportunidade futura catalogada pela sonda `ST-08` (`INS-043`):**
   - *Hoisting* de `_0eu_globals_t * const _0g = _0G;` no prólogo de funções geradas pelo `euc` + análise de *aliasing* de struct em loops intensivos de múltiplas globais (`multi_global_rw_hotloop`).
