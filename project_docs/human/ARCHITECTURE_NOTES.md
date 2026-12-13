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
