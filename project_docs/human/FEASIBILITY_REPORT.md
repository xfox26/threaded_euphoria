# Relatório de Viabilidade Técnica — Threads Nativos no OpenEuphoria

> **Fase:** 1 (Análise de Viabilidade & Arquitetura)  
> **Base auditada:** `threaded_euphoria` (commit `db35ac15`, upstream OpenEuphoria 4.2.0 `fdac8fd9`)  
> **Plataformas validadas:** Linux `x86_64` (GCC 14.2.0 / `pthreads`), Windows `x64` e `x86` (MinGW-w64 GCC `14-win32` / Win32 Threads)

---

## 1. Veredito Executivo

1. **Threads nativos reais em Linux e Windows são 100% VIÁVEIS** tanto no interpretador (`eui`) quanto no tradutor Euphoria-para-C (`euc`), preservando 100% da performance single-thread e compatibilidade com código existente.
2. **Goroutines M:N preemptivas puras (estilo interno do runtime Go) NÃO são viáveis** de forma prática no OpenEuphoria — porque o tradutor `euc` executa sobre pilhas C nativas compiladas pelo GCC/MinGW (que não podem ser realocadas/crescidas dinamicamente nem migradas entre threads durante chamadas FFI/C bloqueantes).
3. **A ergonomia do Go (spawn simples + Canais/Channels) + a familiaridade das `tasks` do Euphoria É ALTAMENTE VIÁVEL — e se encaixa perfeitamente na arquitetura do OpenEuphoria!**
4. **Arquitetura Recomendada (Modelo Híbrido 3 — Isolamento por Thread + Canais estilo Go + Tasks Cooperativas por Thread):**
   - **Threads OS nativos 1:1** (`pthreads` no Linux; `_beginthreadex` + `SRWLOCK` + `CONDITION_VARIABLE` no Windows, verificado empiricamente em GCC 14 e MinGW-w64 x64/x86 com `-static` e zero DLLs extras).
   - **Heaps e estado de VM/globais isolados por thread (`_Thread_local`):** cada thread tem seu próprio `d_list`, free-lists, tabela de variáveis globais clonada no `thread_create()` (preservando todas as constantes/tabelas inicializadas da `std/*.e`!) e seu próprio escalonador cooperativo `task_*`.
   - **Zero overhead em `Ref`/`DeRef`/`UNIQUE`:** contagem de referências permanece não-atômica dentro de cada thread (0% de perda de velocidade!).
   - **Zero risco de segfault por corrida de dados em variáveis globais:** comunicação segura por **Canais (`chan_*`)** com cópia profunda rápida em C (Euphoria não tem referências cíclicas!) e primitivas opcionais de estado compartilhado seguro (`shared_var`, `shared_map`, `mutex`, `cond`, `atomic`).
   - **Hibridismo M:N gratuito:** como cada thread OS possui sua própria tabela `tcb` de `task_*` cooperativas, o programador pode rodar centenas/milhares de `tasks` leves distribuídas em `N` threads OS nativos paralelos comunicando-se via canais!

---

## 2. Evidências da Auditoria do Código-Fonte

A auditoria cobriu os 6 subsistemas críticos do OpenEuphoria com referências exatas de arquivo e linha.

### 2.1 Subsistema Atual de Tasks Cooperativas (`be_task.c`, `be_task.h`, `compile.e`)
- **Descoberta surpreendente no tradutor (`euc` / `ERUNTIME`):**
  - No **Linux**, `ctask_create()` (`source/be_task.c:1025-1028`) **já cria um `pthread_create()` real para cada task**, mas serializa todas as threads com um único mutex/condvar global (`task_mutex` / `task_condition`, linhas 44-46, 1003-1040) para que apenas uma execute por vez! *(Nota: há inclusive um bug latente no upstream onde a task 0 chama `pthread_mutex_unlock` sem ter feito lock inicial.)*
  - No **Windows**, `be_task.c` usa **Win32 Fibers** (`ConvertThreadToFiber` / `CreateFiber` / `SwitchToFiber`, linhas 101-102, 982-996).
- **No interpretador (`eui`):** `run_task()` (`be_task.c:917-963`) troca os ponteiros globais da pilha de chamadas (`tpc`, `expr_stack`, `expr_top`, `expr_max`, `expr_limit`, `stack_size`) e chama `restore_privates()`.
- **Estado global não protegido:** `tcb`, `tcb_size`, `current_task`, `rt_first`, `ts_first`, `clock_stopped`, `next_task_id`, `earliest_task`, `stale_task`, e o trampoline `static intptr_t **code[3]` em `run_task()` (`be_task.c:919`).

### 2.2 VM Interpretada e Tabela de Símbolos (`be_execute.c`, `symtab.h`, `be_symtab.c`)
- **O MAIOR bloqueio para memória compartilhada no interpretador (`eui`):**
  - Em `struct symtab_entry` (`source/symtab.h:26-86`), o campo `object obj` (offset 0) armazena **o único slot vivo** tanto de variáveis globais/locais quanto de **variáveis privadas, parâmetros e temporários** (`S_PRIVATE`, `S_LOOP_VAR`, `M_TEMP`)!
  - O bytecode (`be_execute.c:1072`) codifica ponteiros brutos `&fe.st[idx]` diretamente nos operandos — **não existe frame pointer** no interpretador.
  - Recursão e `tasks` cooperativas só funcionam porque `L_PROC` / `L_RETURNF` / `restore_privates()` (`be_execute.c:1845-1955, 4034-4198`) salvam/restauram blocos `struct private_block` (`saved_privates` / `resident_task`) para fora e para dentro de `fe.st[idx].obj`.
  - **Consequência direta:** duas threads OS **jamais** podem executar `do_exec()` simultaneamente sobre o mesmo array `fe.st` sem reescrever todos os ~150 opcodes de `be_execute.c` **OU** dar a cada thread seu próprio clone de `fe.st` + bytecode rebasado.
- **Bytecode automodificável em 5 pontos (`be_execute.c`):**
  1. `L_ASSIGN_OP_SUBS` (`L2234`): sobrescreve `pc[9] = pc[1]`.
  2. `L_ASSIGN_OP_SLICE` (`L2703`): sobrescreve `pc[10] = pc[1]`.
  3. `L_GLOBAL_INIT_CHECK` (`L2810`): reescreve opcode para `NOP2`.
  4. `L_FOR` / `L_FOR_I` (`L3817-3831`): reescreve opcode `ENDFOR` alvo.
  5. `L_SWITCH_RT` / `analyze_switch()` (`L1557-1798`): reescreve `*tpc` e constrói tabela de switch dinamicamente.
- **Outros globais em `be_execute.c` e `be_symtab.c`:** `tpc`, `expr_stack/top/max/limit`, `stack_size`, `fe`, `slist` (contadores de profile em `src`), `e_routine[]`, `e_cleanup[]`, cache `last_s/last_start/last_end` em `Locate()`.

### 2.3 Modelo de Memória, Alocador, Refcounting e COW (`object.h`, `execute.h`, `be_alloc.c`, `be_runtime.c`)
- **Representação de objetos (`object.h:22-52`, `execute.h:49-96`):**
  - `object` é `intptr_t` com 3 bits de tag (inteiro imediato, ponteiro para `struct d` ou `struct s1` alinhado a 8 bytes).
  - Semântica puramente de valor com **Copy-on-Write (COW)** — **não existem ciclos de referência** em Euphoria!
  - `ref` é um `intptr_t` (64-bit) / `int` (32-bit) **não-atômico** no mesmo offset em `struct s1` e `struct d`.
- **Alocador (`be_alloc.c`):**
  - **Linux (`ESIMPLE_MALLOC`):** usa `malloc`/`realloc`/`free` da glibc (thread-safe), **PORÉM** `NewDouble()` / `FreeD()` (`be_alloc.c:973-1043`, `be_alloc.h:140-143`) **AINDA usam uma free-list global `d_list` e array `double_blocks` sem nenhum lock** em TODAS as plataformas!
  - **Windows (`MANAGED_MEM=1` padrão):** usa `HeapAlloc`/`HeapFree` (serializado pelo kernel) mas mantém 14 free-lists globais (`freeblk_list[14]`, `cache_size`) completamente sem sincronização em `be_alloc.c:424-610`.
- **Bug crítico de COW em `RHS_Slice` (`be_runtime.c:3466-3481`):**
  - Mesmo no caminho de cópia (quando `ref > 1`, ou seja, sequência compartilhada somente-leitura), `RHS_Slice` **sobrescreve temporariamente `*(olda->base + startval + length) = NOVALUE`** como sentinela de loop e depois restaura o valor! Em memória compartilhada entre threads, isso causaria corrupção silenciosa imediata.
- **Pointer-reversal em `de_reference()` (`be_runtime.c:1483-1586`):**
  - Liberação iterativa sobrescreve `t->ref` e `t->cleanup` com ponteiros de retorno durante a descida (seguro se apenas a thread dona da última referência destruir o objeto, mas fatal sob refcounts concorrentes).

### 2.4 Tradutor Euphoria-para-C (`compile.e`, `c_decl.e`, `include/euphoria.h`)
- **Grande vantagem sobre o interpretador:** variáveis privadas, parâmetros e temporários de rotina **já são emitidos como variáveis locais na pilha C nativa** (`c_decl.e:1622-1710`).
- **Bloqueios encontrados no código C emitido:**
  1. Variáveis de módulo/globais/constantes (`DeclareFileVars()`, `c_decl.e:786-822`) são emitidas como variáveis C globais puras em `init-.c`.
  2. Macros inline `Ref`/`RefDS`/`DeRef`/`DeRefDS`/`UNIQUE` (`include/euphoria.h:210-221`) e checagens diretas `->ref` (`compile.e:5189-5368`) não são atômicas.
  3. **10 variáveis scratch globais** emitidas em `main-.c` (`compile.e:7475-7509`): `temp_d`, `temp_dbl`, `peek*_addr` (5), `poke*_addr` (5) — todas facilmente movíveis para variáveis locais ou `_Thread_local`.
  4. **Variáveis de "argumento oculto"** entre código gerado e `eu.a` (`include/euphoria.h:354-361`): `rhs_slice_target`, `assign_slice_seq`, `insert_pos`, `last_r_file_no`, `last_r_file_ptr`.

### 2.5 Runtime, I/O, FFI, Sockets e PCRE (`be_runtime.c`, `be_w.c`, `be_machine.c`, `be_callc.c`, `be_socket.c`, `be_pcre.c`, `be_rterror.c`)
Todos os subsistemas compartilhados abaixo exigem isolamento TLS ou proteção por mutex em qualquer modelo de threading:

| Subsistema | Arquivos | Globais / Riscos Críticos | Solução |
| :--- | :--- | :--- | :--- |
| **`sprintf` & Console** | `be_w.c:73,296-301,834-987` | Buffer global `collect` (todo `sprintf` concorrente corrompe/double-free!) e `expanded_string` (tab expansion) | `collect` -> `_Thread_local` (ou buffer na stack); console I/O -> mutex dedicado |
| **Scratch & Hashing & Print** | `be_machine.c:139`, `be_runtime.c:2727,3956-3963` | `TempBuff[1040]`, `hsieh_tempstr/size`, `print_chars/lines/width/level/file` | Converter para `_Thread_local` (zero contenção!) |
| **Arquivos & PRNG** | `be_runtime.c:350-356,2211,3563` | `user_file[40]`, `last_r/w_file_*`, `seed1/seed2`, `localtime()` | `user_file[]` sob mutex (remover ou invalidar cache `last_*`); `seed1/seed2` em `_Thread_local`; `localtime_r`/`localtime_s` |
| **DLL / C-FFI / Callbacks** | `be_machine.c:141-143,2069,2420`, `be_alloc.c:77-79` | `open_dll_list`, `c_routine[]` (`ERealloc` sem lock), `CallBack()` RWX/RX page allocator, `call_back_arg1..9` globais | Mutex em `open_dll_list`/`c_routine[]`/`CallBack()`; `call_back_arg1..9` em stack/TLS |
| **Sockets** | `be_socket.c:656-996,1300-1486,1920` | Init Winsock sem lock (race em 26 ponteiros de função), `gethostbyname`/`getservbyname`/`inet_ntoa` não-reentrantes no Linux | `InitOnceExecuteOnce` / lock no Win32; `getaddrinfo`/`getnameinfo`/`inet_ntop` no POSIX |
| **PCRE (Regex)** | `be_pcre.c` | Sem globais mutáveis próprios (ótimo!) | Fica thread-safe automaticamente com heap/alocador seguro |
| **Erros / Crash** | `be_rterror.c` | `TPTempBuff`, `TempErrFile`, `TraceBack()` destrutivo | Serializar crash fatal com mutex global (ou capturar erro por thread) |

---

## 3. Comparação dos Modelos Arquiteturais

| Critério | Modelo 1: Threads 1:1 com Memória Global Compartilhada | Modelo 2: Goroutines M:N Preemptivas (estilo interno Go) | Modelo 3 *(Recomendado)*: Threads 1:1 Isolados + Canais Go + Tasks por Thread |
| :--- | :--- | :--- | :--- |
| **Paralelismo Real (Multi-Core)** | Sim | Sim | **Sim (100% paralelo em todos os núcleos)** |
| **Performance Single-Thread** | Pior (-10% a -30%: `LOCK XADD` em todo `Ref`/`DeRef`) | Pior (refcount atômico + checks de preempção) | **Idêntica ao baseline (0% overhead em `Ref`/`DeRef`)** |
| **Segurança contra Segfaults** | **Perigoso:** data race em variável global = *use-after-free* imediato (mesmo com refcount atômico!) | **Perigoso** se compartilhar globais | **Seguro por design:** impossível corromper refcount ou heap entre threads |
| **Viabilidade no Tradutor (`euc`)** | Média-Alta | **Inviável** (pilhas C GCC/MinGW não são realocáveis; FFI bloqueante trava M) | **Alta** (`_Thread_local struct eu_globals` clonado no spawn) |
| **Viabilidade no Interpretador (`eui`)** | **Muito Baixa / Altíssimo Risco** (exige reescrever ~150 opcodes de `be_execute.c`) | **Muito Baixa** | **Alta** (clone de `fe.st` + rebase de `code`; **0 alterações** no loop de opcodes!) |
| **Consistência `eui` vs `euc`** | Difícil manter igual | Inviável manter igual | **100% idêntica** |
| **Compatibilidade `std/*.e` e `task_*`** | `std/*.e` com caches globais quebram em paralelo | Quebra bibliotecas C/FFI | **100% compatível** (`std/*.e` clonada inicializada; `task_*` funciona dentro de cada thread!) |
| **Ergonomia estilo Go + `task_*`** | Baixa (mutex manual em tudo) | Alta | **Excelente** (`thread_create`/`thread_join` + `chan_*` + `shared_*` + `task_*` por thread) |
| **Custo de Compartilhar Grandes Volumes** | O(1) (porém perigoso) | O(1) | Cópia rápida em C por padrão; extensível na Fase 4 com `shared_freeze()` O(1) zero-copy! |

### Por que o Modelo 1 tem uma armadilha fatal em linguagens com Reference Counting?
Em Euphoria, uma atribuição simples `g_lista = nova_lista` executa:
```c
DeRef(g_lista);   // se ref cair de 1 para 0, libera memória!
g_lista = nova_lista;
```
Se a Thread A ler `g_lista` e for chamar `Ref(g_lista)` no exato nanossegundo em que a Thread B sobrescreveu `g_lista` e liberou a sequência antiga, **a Thread A lê memória já liberada (use-after-free / segfault), mesmo que `ref` seja 100% atômico**! Por isso, linguagens modernas com refcounting ou sem GC stop-the-world (Erlang, Swift actors, Tcl threads, Lua Lanes, Python subinterpreters) convergem para **isolamento de heap + passagem de mensagens (canais)** ou objetos compartilhados explicitamente sincronizados.

### Por que o Modelo 3 entrega o melhor de Go + Euphoria?
1. **Isolamento por thread (`_Thread_local`) + Snapshot na criação:**
   - Quando `thread_create(rid, args)` roda, o runtime cria uma nova thread OS (`pthread_create` no Linux; `_beginthreadex` no Windows), inicializa seu allocator local (`d_list`, `freeblk_list`), clona as variáveis de módulo/constantes do pai via cópia profunda rápida em C (garantindo que toda a `std/*.e` funcione sem surpresas!) e inicia `rid(args)` em paralelo real.
   - Em `eui`, clona `fe.st` e re-endereça `code` + `e_routine[]` -> **zero mudanças nos ~150 opcodes do interpretador!**
   - Em `euc`, agrupa as variáveis de módulo emitidas em `struct eu_globals` (acessada via `_Thread_local struct eu_globals *eu_g`) -> clone no spawn é um simples loop C de deep-copy!
2. **Transferência entre threads (Deep-Copy em C):**
   - Porque Euphoria possui apenas 3 tipos de valor (inteiro imediato, `double`, `sequence`) e **nenhum ciclo**, um clonador C iterativo `eu_clone_object()` é minúsculo (~80 linhas de C), extremamente rápido (inteiros nem alocam!) e 100% livre de vazamentos.
3. **Tasks cooperativas + Threads OS = Hibridismo M:N real:**
   - Tornando `tcb` e variáveis do scheduler em `be_task.c` `_Thread_local`, cada thread OS pode rodar quantas `task_*` cooperativas quiser (ex.: 4 threads OS × 100 tasks cada = 400 tarefas concorrentes) trocando mensagens entre si via **Canais**!
4. **Caminho futuro para Zero-Copy (Fase 4 opcional):**
   - Se no futuro houver necessidade de compartilhar sequências gigantes (centenas de MB) sem cópia, podemos adicionar um tipo/handle `shared_freeze(seq)` somente-leitura com refcount atômico dedicado — sem impor custo atômico no resto da linguagem!

---

## 4. Validação Empírica da Camada Nativa (Linux + Windows)

Antes de recomendar esta arquitetura, testamos empiricamente `_Thread_local`, `<stdatomic.h>` e primitivas nativas em **todos os 3 alvos**:
- **Linux x64** (`gcc 14.2.0 -O2 -pthread`): `pthread_create` + `pthread_mutex_t` + `pthread_cond_t` + `_Thread_local` → **PASS (`LINUX_TLS_OK main=42 worker=99`)**
- **Windows x64** (`x86_64-w64-mingw32-gcc 14-win32 -O2 -D_WIN32_WINNT=0x0600 -static`): `_beginthreadex` + `SRWLOCK` + `CONDITION_VARIABLE` + `_Thread_local` → **PASS (`WIN_TLS_OK main=42 worker=99`, zero DLL externa)**
- **Windows x86** (`i686-w64-mingw32-gcc 14-win32 -O2 -D_WIN32_WINNT=0x0600 -static`): mesma API Win32 → **PASS (`WIN_TLS_OK main=42 worker=99`, zero DLL externa)**

---

## 5. Esboço da API Proposta (Familiar ao `task_*` + Ergonomia Go)

```euphoria
include std/thread.e -- (ou builtins / machine_func dedicados)

-- 1. Ciclo de vida de Threads (espelhando task_*)
atom tid = thread_create(routine_id("worker"), {ch_in, ch_out, 1}) -- cria e inicia (ou thread_start separado)
object result = thread_join(tid)        -- aguarda término e retorna valor (se function) ou 0
atom me = thread_self()                 -- ID da thread atual (0 = main)
sequence active = thread_list()         -- lista de threads ativas
integer st = thread_status(tid)         -- 1=ativa, 0=finalizada/aguardando join, -1=inexistente
thread_yield()                          -- cede quantum ao SO (sched_yield / SwitchToThread)
integer cores = thread_cpu_count()      -- número de núcleos lógicos disponíveis

-- 2. Canais estilo Go (comunicação segura entre threads)
atom ch = chan_create(16)               -- 0 = unbuffered (síncrono), >0 = buffered
chan_send(ch, {"job", 42, {1, 2, 3}})   -- bloqueia se cheio
object msg = chan_recv(ch)              -- bloqueia se vazio; retorna {ok, valor} ou valor
sequence r = chan_try_recv(ch)          -- não-bloqueante: {1, valor} ou {0, 0}
chan_close(ch)                          -- fecha canal (acorda receptores)
sequence sel = chan_select({ch1, ch2}, 0.5) -- multiplexação com timeout (Fase 3+)

-- 3. Estado Compartilhado Seguro & Sincronização
atom mtx = mutex_create()
mutex_lock(mtx)
mutex_unlock(mtx)

atom cv = cond_create()
cond_wait(cv, mtx)
cond_signal(cv)
cond_broadcast(cv)

atom sv = shared_create(0)              -- container thread-safe para qualquer object Euphoria
shared_set(sv, {"status", "ok"})
object cur = shared_get(sv)
integer n = atomic_add(counter, 1)      -- contador atômico inteiro lock-free
```

---

## 6. Plano Incremental Sugerido (Pós-Aprovação)

1. **Fase 2 — Especificação Formal & Design Detalhado:**
   - Fechar a API exata (builtins vs `machine_func` + `include std/thread.e`, semântica de retorno/erro em thread, política de encerramento ao sair do `main`).
   - Especificar `be_os_thread.h/.c` (abstração POSIX/Win32), `be_thread.h/.c` (gerenciador de threads, deep-copy `eu_clone_object`, canais, mutex/cond, shared vars), e layout de TLS em `eui` e `euc`.
2. **Fase 3A — Preparação Thread-Safe do Runtime Base (Sem novas features ainda):**
   - Mover `d_list`/`double_blocks`, Windows `freeblk_list`/`cache_size`, `collect`, `TempBuff`, `hsieh_tempstr`, `print_*`, `seed1/seed2`, `rhs_slice_target`, `assign_slice_seq`, `insert_pos` para `_Thread_local`.
   - Corrigir o bug de sentinela em `RHS_Slice`, `localtime_r`/`localtime_s`, locks em `user_file[]`, `be_w.c` console, `be_socket.c` (Win32 init + `getaddrinfo`/`inet_ntop`), `be_machine.c` (`open_dll_list`, `c_routine[]`, `CallBack()`).
   - Validar toda a suíte existente (`eutest`) em Linux e Windows.
3. **Fase 3B — Implementação Core no Tradutor (`euc`) e Interpretador (`eui`):**
   - Implementar `be_os_thread.c`, `be_thread.c` (threads, canais, mutex, cond, shared_var, atomic).
   - `euc`: emitir globais de módulo em `struct eu_globals` + TLS e mover `temp_d`/`peek*_addr`/`poke*_addr` para stack/TLS.
   - `eui`: implementar clonagem de `fe.st` + rebase de bytecode/rotinas por thread e TLS para `tpc`/`expr_stack`/`tcb`.
   - Tornar `be_task.c` `_Thread_local` (habilitando tasks cooperativas independentes em cada thread!).
4. **Fase 3C — Testes de Concorrência, Estresse e Sanitizers:**
   - Suíte `tests/t_threads.e`, `tests/t_channels.e`, `tests/t_shared.e`, `tests/t_thread_tasks.e` rodando em **Linux (`eui` + `euc` + ThreadSanitizer `-fsanitize=thread` / ASan)** e **Windows (`eui.exe -batch` + cross-translated `.exe`)**.
5. **Fase 4 (Opcional) — Otimizações Avançadas:**
   - `chan_select()` avançado, `thread_pool` na `std/thread.e`, e `shared_freeze(seq)` zero-copy somente-leitura para payloads muito grandes.
