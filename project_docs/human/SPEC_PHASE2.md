# Especificação Técnica & API — Fase 2 (MVP v1 — Opção C)

> **Projeto:** `threaded_euphoria`  
> **Status:** Atualizada com **Opção C + `shared_add`** e contrato completo de **C FFI & Callbacks** (pronta para aprovação final antes da Fase 3)  
> **Arquitetura Base:** Modelo Híbrido 3 (`ADR-004` e `ADR-005` aprovados) — Threads OS 1:1 com heaps/globais isolados (`_Thread_local`) + snapshot no spawn + Mailbox por thread + Variáveis Compartilhadas Seguras + Canais estilo Go + Mutexes + `task_*` cooperativas por thread.  
> **Plataformas Alvo:** Linux (`linux-x64` / `pthreads`) e Windows (`windows-x64`, `windows-x86` / Win32 Threads `-static`).

---

## 1. Decisões Fechadas para a v1 (MVP — Opção C)

| Decisão | Escolha Aprovada |
| :--- | :--- |
| **Exposição da API** | Biblioteca padrão `include std/thread.e` sobre `machine_func`/`machine_proc` (opcodes `M_*` na faixa `200..234`), sem criar palavras reservadas nem quebrar código legado. |
| **Criação / Início de Thread** | `thread_create(rid, args, auto_start)` cria **suspensa por padrão** (`auto_start = 0`), espelhando `task_create()`; passar `auto_start = 1` inicia imediatamente (1 linha estilo Go). `thread_start(tid)` inicia threads suspensas. Aceita `procedure` e `function`. |
| **Erro Fatal em Thread Filha** | **Captura isolada por padrão** (via `setjmp`/`longjmp` no trampoline da thread filha): registra erro e estado `THREAD_ERROR`, acessível via `thread_join(tid)` e `thread_error(tid)`. Política global configurável (`THREAD_CRASH_ISOLATE` vs `THREAD_CRASH_ABORT`). |
| **Saída da `main` com Threads Pendentes** | Encerra o processo imediatamente, mas **emite alerta no `stderr` E gera `ex.err`** listando as threads pendentes (ID, rotina, estado, tempo de vida e diagnóstico). |
| **Escopo da v1 (Opção C + `shared_add`)** | **`thread_*`** (incluindo **mailbox direta** `thread_send`/`thread_recv`/`thread_try_recv`), **`shared_*`** (`shared_create`/`get`/`set`/`add`/`destroy`), **`chan_*`** (buffered/unbuffered, `try_send`/`try_recv`, `close`) e **`mutex_*`**. *(Itens `cond_*`, `chan_select()`, `thread_pool`, `shared_freeze()` e auto-attach de foreign threads C ficam para v2 / Fase 4.)* |

---

## 2. Especificação da API Pública (`include/std/thread.e`)

```euphoria
include std/thread.e
```

### 2.1 Constantes Públicas

```euphoria
-- Estados de Thread (retornados por thread_status)
public constant
    THREAD_NOT_FOUND = -1, -- ID inexistente ou já coletado/descartado
    THREAD_SUSPENDED =  0, -- Criada com auto_start = 0, aguardando thread_start()
    THREAD_RUNNING   =  1, -- Em execução ativa no SO
    THREAD_FINISHED  =  2, -- Finalizou com sucesso (aguardando thread_join)
    THREAD_ERROR     =  3  -- Finalizou com erro de runtime capturado (ver thread_error)

-- Políticas de Crash em Thread Filha (thread_set_crash_policy)
public constant
    THREAD_CRASH_ISOLATE = 0, -- Padrão: captura erro na thread filha sem derrubar o processo
    THREAD_CRASH_ABORT   = 1  -- Comportamento clássico: grava ex.err e encerra o processo todo

-- Status de Operações em Canais e Mailbox
public constant
    CHAN_CLOSED = -1, -- Canal fechado (ou thread destino inexistente/finalizada na mailbox)
    CHAN_EMPTY  =  0, -- Canal/mailbox vazio (em try_recv)
    CHAN_FULL   =  0, -- Canal cheio (em try_send)
    CHAN_OK     =  1  -- Operação bem-sucedida

-- Status de Retorno do thread_join()
public constant
    JOIN_OK    = 1,   -- Thread terminou normalmente; segundo elemento é o valor retornado (0 para procedure)
    JOIN_ERROR = 0    -- Thread terminou com erro capturado; segundo elemento é a string de erro
```

---

### 2.2 API de Threads & Mailbox Direta (`thread_*`)

#### Ciclo de Vida e Controle
- **`public function thread_create(integer rid, sequence args = {}, integer auto_start = 0)` → `atom`**
  - Valida `rid` (`procedure` ou `function`, não `type`) e a aridade de `args`.
  - Captura **snapshot profundo** das variáveis de módulo/globais e constantes inicializadas da thread chamadora + empacota `args` em `eu_msg_t` (Seção 4.2).
  - Cria automaticamente a **mailbox interna** (fila FIFO sem limite fixo, respaldada pelo mesmo motor de canal) da nova thread. *(A thread principal `tid = 0` também possui sua própria mailbox inicializada no startup!)*
  - `auto_start = 0` (padrão): cria em `THREAD_SUSPENDED`. `auto_start != 0`: inicia imediatamente em `THREAD_RUNNING`.
- **`public function thread_start(atom tid)` → `integer`**
  - Dispara a thread OS de uma thread em `THREAD_SUSPENDED`. Retorna `1` em sucesso, `0` se inválida ou já iniciada.
- **`public function thread_join(atom tid)` → `sequence`**
  - Bloqueia até o término de `tid`, faz join no SO e libera o slot.
  - Se `tid` estiver em `THREAD_SUSPENDED` ou for `thread_self()`, retorna `{JOIN_ERROR, msg}` sem deadlock.
  - Retorno: `{JOIN_OK, valor}` (`0` para `procedure`, valor retornado clonado para `function`) ou `{JOIN_ERROR, mensagem_erro}`.
- **`public procedure thread_join_all()`**
  - Aguarda todas as threads em `THREAD_RUNNING` (ou já finalizadas aguardando join) diferentes da thread atual. Não inicia threads `THREAD_SUSPENDED`.
- **`public function thread_self()` → `atom`** — Retorna `0` na `main` ou `tid >= 1` nas filhas.
- **`public function thread_status(atom tid)` → `integer`** — Retorna `THREAD_*`.
- **`public function thread_error(atom tid)` → `sequence`** — Retorna string de erro se `THREAD_ERROR`, ou `""`.
- **`public function thread_list()` → `sequence`** — Lista de `tid`s vivos/não coletados (inclui `0`).
- **`public procedure thread_yield()`** — Cede quantum ao SO (`sched_yield` / `SwitchToThread`).
- **`public procedure thread_sleep(atom seconds)`** — Dorme apenas a thread atual (`nanosleep` / `Sleep`).
- **`public function thread_cpu_count()` → `integer`** — Quantidade de CPUs lógicas.
- **`public procedure thread_set_crash_policy(integer policy)` / `public function thread_get_crash_policy()` → `integer`**

#### Mailbox Direta por Thread (Ergonomia Estilo Erlang / Ator)
Cada thread (inclusive `main`, `tid = 0`) possui uma mailbox embutida (reaproveitando 100% o motor de fila/canal + `eu_msg_t`):
- **`public function thread_send(atom tid, object msg)` → `integer`**
  - Empacota `msg` em `eu_msg_t` e coloca na caixa de entrada da thread `tid` (não-bloqueante enquanto houver memória).
  - Retorna `1` (`CHAN_OK`) se entregue na mailbox da thread destino (aceita envio mesmo enquanto `tid` ainda está `THREAD_SUSPENDED`, para que ela já encontre mensagens ao iniciar!).
  - Retorna `0` se `tid` não existir ou já tiver terminado (`THREAD_FINISHED`/`THREAD_ERROR`/`THREAD_NOT_FOUND`).
- **`public function thread_recv()` → `object`**
  - Bloqueia até haver uma mensagem na mailbox da **thread atual** e retorna diretamente o `object` desempacotado! *(Sem tupla extra porque a própria thread está viva e sua mailbox só fecha quando ela termina.)*
- **`public function thread_try_recv()` → `sequence`**
  - Versão não-bloqueante da mailbox da thread atual: retorna `{CHAN_OK, msg}` se havia mensagem, ou `{CHAN_EMPTY, 0}` se vazia.

---

### 2.3 API de Variáveis Compartilhadas Seguras (`shared_*`)

Substitui o padrão inseguro de "global mutável entre threads" por um container sincronizado capaz de armazenar qualquer `object` Euphoria (com isolamento de heap via `eu_msg_t`), mais operação atômica numérica `shared_add`:

- **`public function shared_create(object initial_val = 0)` → `atom`**
  - Cria uma variável compartilhada inicializada com `initial_val` (empacotada em `eu_msg_t`) e retorna handle `atom sv >= 1`.
- **`public function shared_get(atom sv)` → `object`**
  - Lê o valor atual sob lock e desempacota uma cópia limpa no heap local da thread chamadora. *(Para valores inteiros/atoms imediatos, zero alocação de sequência!)*
- **`public procedure shared_set(atom sv, object val)`**
  - Substitui atomicamente o valor armazenado em `sv` por `val` (liberando a `eu_msg_t` anterior).
- **`public function shared_add(atom sv, atom delta)` → `atom`**
  - Operação **read-modify-write atômica** sob o lock interno do container: se o valor atual em `sv` for numérico (`integer` ou `atom`), soma `delta`, armazena o novo valor e **retorna o novo valor resultante** em 1 única chamada (sem precisar de mutex manual!). Se o valor atual for uma `sequence`, dispara erro de runtime (`"shared_add requires a numeric shared value"`).
- **`public procedure shared_destroy(atom sv)`**
  - Libera o container e a `eu_msg_t` armazenada (com contagem de referência interna segura).

---

### 2.4 API de Canais Estilo Go (`chan_*`)

- **`public function chan_create(integer capacity = 0)` → `atom`** — `0` = unbuffered (rendezvous síncrono); `>0` = buffered FIFO ring buffer.
- **`public function chan_send(atom ch, object val)` → `integer`** — Bloqueante; retorna `CHAN_OK` (`1`) ou `CHAN_CLOSED` (`-1`).
- **`public function chan_try_send(atom ch, object val)` → `integer`** — Não-bloqueante; retorna `CHAN_OK` (`1`), `CHAN_FULL` (`0`) ou `CHAN_CLOSED` (`-1`).
- **`public function chan_recv(atom ch)` → `sequence`** — Bloqueante; retorna `{CHAN_OK, val}` ou `{CHAN_CLOSED, 0}` (após drenar buffer).
- **`public function chan_try_recv(atom ch)` → `sequence`** — Não-bloqueante; retorna `{CHAN_OK, val}`, `{CHAN_EMPTY, 0}` ou `{CHAN_CLOSED, 0}`.
- **`public procedure chan_close(atom ch)`** — Fecha o canal (idempotente) e acorda todas as threads bloqueadas.
- **`public function chan_is_closed(atom ch)` → `integer`** — `1` se fechado, `0` se aberto.
- **`public function chan_len(atom ch)` → `integer`** / **`public function chan_cap(atom ch)` → `integer`**
- **`public procedure chan_destroy(atom ch)`** — Fecha e marca para liberação segura via refcount atômico interno.

---

### 2.5 API de Mutexes (`mutex_*`)

- **`public function mutex_create()` → `atom`**
- **`public procedure mutex_lock(atom mtx)`**
- **`public function mutex_trylock(atom mtx)` → `integer`** (`1` adquiriu, `0` ocupado)
- **`public procedure mutex_unlock(atom mtx)`**
- **`public procedure mutex_destroy(atom mtx)`**

---

### 2.6 Exemplo Completo (Opção C + `shared_add`)

```euphoria
include std/io.e
include std/thread.e

atom jobs      = chan_create(16)
atom progresso = shared_create(0)
atom cancelar  = shared_create(0)
atom file_mtx  = mutex_create()
atom logger_id = 0

procedure logger_thread()
    while 1 do
        object msg = thread_recv()
        if equal(msg, "FIM") then exit end if
        printf(1, "[LOG] %s\n", {msg})
    end while
end procedure

function worker(integer id, integer log_fn)
    integer feitos = 0
    while 1 do
        if shared_get(cancelar) then exit end if
        sequence item = chan_recv(jobs)
        if item[1] != CHAN_OK then exit end if

        integer n = item[2]
        mutex_lock(file_mtx)
        printf(log_fn, "worker %d: %d^2 = %d\n", {id, n, n * n})
        mutex_unlock(file_mtx)

        atom atual = shared_add(progresso, 1) -- atômico em 1 linha!
        thread_send(logger_id, sprintf("Worker %d concluiu %d (total=%d)", {id, n, atual}))
        feitos += 1
    end while
    return feitos
end function
```

---

## 3. Opcodes `machine_func` / `machine_proc` (`source/execute.h`)

Faixa reservada **`200..234`** (upstream termina em `M_MACHINE_INFO = 106`):

| Código | Constante | Tipo | Argumento `x` | Retorno |
| :--- | :--- | :--- | :--- | :--- |
| `200` | `M_THREAD_CREATE` | `func` | `{rid, args, auto_start}` | `atom tid` |
| `201` | `M_THREAD_START` | `func` | `tid` | `integer` (`1`/`0`) |
| `202` | `M_THREAD_JOIN` | `func` | `tid` | `{JOIN_OK\|JOIN_ERROR, val\|msg}` |
| `203` | `M_THREAD_JOIN_ALL` | `proc` | `0` | — |
| `204` | `M_THREAD_SELF` | `func` | `0` | `atom tid` |
| `205` | `M_THREAD_STATUS` | `func` | `tid` | `integer` |
| `206` | `M_THREAD_ERROR` | `func` | `tid` | `sequence` (string) |
| `207` | `M_THREAD_LIST` | `func` | `0` | `sequence` de `atom`s |
| `208` | `M_THREAD_YIELD` | `proc` | `0` | — |
| `209` | `M_THREAD_SLEEP` | `proc` | `seconds` | — |
| `210` | `M_THREAD_CPU_COUNT` | `func` | `0` | `integer` |
| `211` | `M_THREAD_CRASH_POLICY` | `func` | `policy` (ou `-1` para ler) | `integer` |
| `212` | `M_THREAD_SEND` | `func` | `{tid, msg}` | `integer` (`1`/`0`) |
| `213` | `M_THREAD_RECV` | `func` | `0` | `object` |
| `214` | `M_THREAD_TRY_RECV` | `func` | `0` | `{CHAN_OK\|CHAN_EMPTY, msg\|0}` |
| `215` | `M_CHAN_CREATE` | `func` | `capacity` | `atom ch` |
| `216` | `M_CHAN_SEND` | `func` | `{ch, val}` | `integer` (`CHAN_OK`/`CHAN_CLOSED`) |
| `217` | `M_CHAN_TRY_SEND` | `func` | `{ch, val}` | `integer` (`CHAN_OK`/`CHAN_FULL`/`CHAN_CLOSED`) |
| `218` | `M_CHAN_RECV` | `func` | `ch` | `{CHAN_OK\|CHAN_CLOSED, val\|0}` |
| `219` | `M_CHAN_TRY_RECV` | `func` | `ch` | `{CHAN_OK\|CHAN_EMPTY\|CHAN_CLOSED, val\|0}` |
| `220` | `M_CHAN_CLOSE` | `proc` | `ch` | — |
| `221` | `M_CHAN_IS_CLOSED` | `func` | `ch` | `integer` (`1`/`0`) |
| `222` | `M_CHAN_LEN` | `func` | `ch` | `integer` |
| `223` | `M_CHAN_CAP` | `func` | `ch` | `integer` |
| `224` | `M_CHAN_DESTROY` | `proc` | `ch` | — |
| `225` | `M_MUTEX_CREATE` | `func` | `0` | `atom mtx` |
| `226` | `M_MUTEX_LOCK` | `proc` | `mtx` | — |
| `227` | `M_MUTEX_TRYLOCK` | `func` | `mtx` | `integer` (`1`/`0`) |
| `228` | `M_MUTEX_UNLOCK` | `proc` | `mtx` | — |
| `229` | `M_MUTEX_DESTROY` | `proc` | `mtx` | — |
| `230` | `M_SHARED_CREATE` | `func` | `initial_val` | `atom sv` |
| `231` | `M_SHARED_GET` | `func` | `sv` | `object` |
| `232` | `M_SHARED_SET` | `proc` | `{sv, val}` | — |
| `233` | `M_SHARED_ADD` | `func` | `{sv, delta}` | `atom` (novo valor) |
| `234` | `M_SHARED_DESTROY` | `proc` | `sv` | — |

---

## 4. Design Interno do Runtime C

### 4.1 Camada de Abstração OS (`source/be_os_thread.h` / `source/be_os_thread.c`)

Compilada com `-pthread` no Linux e `-D_WIN32_WINNT=0x0600 -static` no MinGW-w64 (zero DLLs externas):

| Primitiva | Linux / POSIX | Windows (`_WIN32`, MinGW `14-win32`) |
| :--- | :--- | :--- |
| `eu_os_thread_t` | `pthread_t` | `HANDLE` (`_beginthreadex` / `WaitForSingleObject` / `CloseHandle`) |
| `eu_os_mutex_t` | `pthread_mutex_t` | `SRWLOCK` (`SRWLOCK_INIT`, `Acquire/TryAcquire/ReleaseSRWLockExclusive`) |
| `eu_os_cond_t` | `pthread_cond_t` | `CONDITION_VARIABLE` (`CONDITION_VARIABLE_INIT`, `SleepConditionVariableSRW`, `Wake`/`WakeAll`) |
| `eu_os_yield()` | `sched_yield()` | `SwitchToThread()` |
| `eu_os_sleep(double s)` | `nanosleep()` | `Sleep((DWORD)(s * 1000.0))` |
| `eu_os_cpu_count()` | `sysconf(_SC_NPROCESSORS_ONLN)` | `GetSystemInfo(&si)` |
| TLS / Atomics | `_Thread_local`, `<stdatomic.h>` | `_Thread_local`, `<stdatomic.h>` |

---

### 4.2 Formato Neutro de Transferência (`eu_msg_t` — `ADR-008`)

Para garantir **zero ponteiros cruzados** entre heaps/slabs `_Thread_local` (`d_list`, `freeblk_list`), todos os objetos que atravessam threads (`args`, snapshot de globais, `thread_send`/`thread_recv`, `chan_send`/`chan_recv`, `shared_get`/`shared_set`, retorno do `thread_join`) são empacotados em `eu_msg_t` alocado diretamente no heap de sistema (`malloc`/`free` brutos):

```c
enum eu_wire_tag {
    EU_WIRE_NOVALUE = 0,
    EU_WIRE_INT     = 1,
    EU_WIRE_DBL     = 2,
    EU_WIRE_SEQ     = 3
};

typedef struct eu_wire_node {
    uint8_t tag;
    union {
        intptr_t  i;
        eudouble  d;
        struct { size_t len; size_t first_child; } seq;
    } v;
} eu_wire_node_t;

typedef struct eu_msg {
    eu_wire_node_t *nodes;
    size_t count;
    size_t cap;
} eu_msg_t;
```

- **Fast-path numérico:** em `shared_var`, valores escalares (`EU_WIRE_INT` / `EU_WIRE_DBL`) podem ficar inline em um `eu_wire_node_t` sem nem alocar `nodes[]` (tornando `shared_get`/`shared_set`/`shared_add` em números praticamente instantâneos!).
- **Não transfere `cleanup_ptr` / `delete_routine`:** `eu_msg_t` transporta apenas dados puros, evitando double-free em handles externos vinculados a `delete_routine`.

---

### 4.3 Protocolo de Canais, Mailbox e Variáveis Compartilhadas (`be_thread.c`)

- **Canais (`eu_chan_t`):** `eu_os_mutex_t lock`, `can_send`, `can_recv`, `rendezvous_ack`, ring buffer FIFO (`cap > 0`) ou handoff síncrono (`cap == 0`), flag `closed`, `_Atomic int refcount`.
- **Mailbox por Thread:** cada `eu_thread_entry` (incluindo `tid = 0`) embute uma fila FIFO ilimitada (lista encadeada de nós `{ eu_msg_t *msg; next; }` sob `lock` + `cond` — sem necessidade de ring buffer fixo e sem bloquear o remetente!). Quando a thread termina, a mailbox é marcada fechada e eventuais mensagens remanescentes são liberadas no cleanup do slot.
- **Variável Compartilhada (`eu_shared_t`):** `eu_os_mutex_t lock`, `eu_msg_t *val` (ou fast-path escalar `is_scalar + scalar_node`), `_Atomic int refcount`. `shared_add` opera diretamente sob `lock` promovendo `int` para `eudouble` automaticamente em overflow de `MININT..MAXINT`.

---

### 4.4 Captura Isolada de Erros (`setjmp`/`longjmp`) e Saída da `main` com Threads Pendentes

- **Erro em thread filha (`CleanUpError_va` em `be_rterror.c:1516` e `SimpleRTFatal` em `be_runtime.c:565`):**
  - Sob `THREAD_CRASH_ISOLATE` (padrão), formata mensagem + contexto (`Locate(tpc)` no `eui` / `last_traced_line` no `euc`) em `_Thread_local eu_thread_err_msg[512]` e executa `longjmp(*eu_thread_err_jmp, 1)` de volta ao trampoline `eu_worker_entry`, que marca `THREAD_ERROR`, limpa o heap/TLS da thread filha e encerra somente a thread.
  - Sob `THREAD_CRASH_ABORT` (ou erro na `main`), serializa `ex.err` sob mutex global de crash e encerra o processo.
- **Saída da `main` com threads pendentes (`Cleanup()` em `be_runtime.c:5697`):**
  - Quando `eu_thread_self_id() == 0` e `status == 0`, `eu_thread_check_pending_on_exit()` verifica se existem threads em `THREAD_RUNNING`.
  - Se `pending_count > 0`: imprime alerta no `stderr`, grava `ex.err` detalhando cada thread pendente (`tid`, nome da rotina, estado, tempo decorrido, contagem de canais/mutexes/shared abertos), dá `fflush(NULL)` e encerra imediatamente com `_exit(1)` (evitando crashes secundários de `dlclose`/`FreeLibrary` enquanto workers ainda rodam).

---

## 5. Isolamento TLS: Interpretador (`eui`) vs Tradutor (`euc`)

### 5.1 Interpretador (`eui` — `be_execute.c`, `be_symtab.c`)
- Clona `fe.st` + re-endereça `sub->u.subp.code` (comprimento em `code[-1]`) e `e_routine[]` para cada thread filha; desempacota snapshot de globais/constantes do pai via `eu_msg_t`; zera privates/temps para `NOVALUE` (`resident_task = -1`, `saved_privates = NULL`).
- Move `fe`, `expr_stack/max/limit/top`, `stack_size`, `tpc`, `SymTabLen`, `Executing`, `TopLevelSub`, `e_routine`, `e_cleanup`, `e_routine_next`, `e_routine_size`, `last_s/start/end` para `_Thread_local`.
- **Zero alterações** nos ~150 opcodes do loop `do_exec()`.

### 5.2 Tradutor (`euc` — `compile.e`, `c_decl.e`, `include/euphoria.h`)
- Agrupa variáveis de módulo e literais em `struct eu_globals` acessada via `_Thread_local struct eu_globals *eu_g = &eu_g_main;`, registrada em `eu_startup(&eu_g_main, count)`.
- Move os 10 scratch globals (`temp_d`, `temp_dbl`, `peek*_addr`, `poke*_addr`) e hidden-args (`rhs_slice_target`, `assign_slice_seq`, `insert_pos`) para `_Thread_local`.
- Na thread filha, aloca novo `struct eu_globals`, desempacota snapshot do pai, chama `InitTask()` local e executa `_00[rid].addr(...)`.

### 5.3 Tasks Cooperativas por Thread (`be_task.c`)
- Move `tcb`, `tcb_size`, `current_task`, `rt_first/ts_first`, `clock_stopped`, `id_wrap`, `next_task_id`, `save_clock`, `stale_task`, `earliest_task`, `code[3]` (e `task_mutex`/`task_condition` no Linux traduzido) para `_Thread_local`, habilitando tasks cooperativas independentes dentro de cada thread OS (e corrigindo o bug upstream de unlock-without-lock na task 0).

---

## 6. Contrato & Design de Bibliotecas C Externas (`open_dll`, `c_func`, `call_back`) com Threads

### 6.1 Abrindo e Chamando DLLs / `.so` (`open_dll`, `define_c_func`, `c_func`, `c_proc`)
- **Abrir antes do `thread_create()` (padrão recomendado — ex.: `libcurl`, `sqlite3`, `openssl`):**
  - `open_dll()` retorna um handle de módulo válido para todo o processo; `define_c_func()`/`define_c_proc()` retorna um índice `integer`. Todas as threads herdam esses valores automaticamente no snapshot e podem chamar `c_func`/`c_proc` **em paralelo real** sem trava global (sem GIL!).
  - **Proteção no runtime (Fase 3A):**
    - `open_dll_list` protegida por mutex.
    - **`c_routine[]` em blocos/chunks fixos de 256 entradas** (`struct arg_info *c_routine_blocks[MAX_BLOCKS]`, onde blocos já alocados nunca se movem — eliminando o risco de `ERealloc` invalidar uma thread executando `call_c()` enquanto outra chama `define_c_func()`!).
    - `TempBuff` em `_Thread_local`.
  - **Responsabilidade da biblioteca C externa:** o runtime garante thread-safety da ponte FFI, mas regras da própria biblioteca C continuam valendo (ex.: na `libcurl`, chamar `curl_global_init()` uma única vez na `main` antes das threads e usar um handle `CURL *` separado por thread; para bibliotecas C não-thread-safe, envolver chamadas em `mutex_lock`/`mutex_unlock`).

### 6.2 Callbacks C (`call_back()`) Dentro de Threads
- **Correções obrigatórias no runtime (Fase 3A/3B):**
  1. **`CallBack()` JIT trampoline allocator (`be_machine.c:2383-2423`):** protegido por mutex; aloca páginas sem revogar permissão executável (`RX`) de trampolines já ativos em outras threads!
  2. **`call_back_arg1..9` e `call_back_result` (`be_alloc.c:77-79`):** migrados de globais singleton para **variáveis locais na pilha C** (eliminando corrupção quando 2+ threads disparam callbacks simultaneamente, como `CURLOPT_WRITEFUNCTION` em downloads paralelos!).
  3. **Resolução determinística em `eui`:** o trampoline de `call_back()` armazena o índice imutável da rotina na `SymTab` (além do `rid`), garantindo que um `call_back()` criado na `main` **ou** dentro de qualquer thread filha resolva corretamente em qualquer thread Euphoria!
- **Matriz de Suporte para Callbacks:**
  - **Callback síncrono disparado na própria thread Euphoria** (ex.: `curl_easy_perform()` chamando `CURLOPT_WRITEFUNCTION`, `qsort()`, `EnumWindows()`): **100% SUPORTADO na v1** (tanto definido na `main` quanto definido dentro da thread filha!).
  - **Callback disparado por uma *foreign thread*** (thread OS criada internamente pela DLL C sem passar por `thread_create()`, ex.: thread de áudio PortAudio/SDL): **bloqueado com erro explícito na v1** (checagem `eu_thread_is_attached()` no topo de `general_call_back` para evitar crash silencioso); **suporte via *auto-attach* planejado para v2**.

### 6.3 Outras Observações Críticas para FFI + Threads
1. **Memória bruta (`allocate`/`free`/`peek`/`poke`):** no Windows (`MANAGED_MEM=1`), `eu_alloc_thread_cleanup()` libera blocos residuais da `freeblk_list` TLS no `default_heap` ao encerrar a thread, tornando seguro até liberar em outra thread; ainda assim recomenda-se alocar/liberar na mesma thread e usar `mutex` para acesso concorrente ao mesmo endereço `poke`/`peek`.
2. **Falhas de hardware em DLLs C (`SIGSEGV` / Access Violation):** a captura via `setjmp` protege contra erros de runtime Euphoria (`RTFatal`), mas um *segfault* dentro de código C nativo encerra o processo inteiro.
3. **Chamadas bloqueantes:** como o modelo é 1:1 OS threads, `c_func` bloqueante (I/O, rede, `curl_easy_perform`) **não** bloqueia outras threads Euphoria (apenas outras `task_*` cooperativas dentro daquela mesma thread OS).
4. **Estado global do SO (`chdir`, `setenv`, `user_file`):** evitar `chdir()`/`setenv()` concorrentes; escrita simultânea no mesmo handle de arquivo `open()` exige `mutex` para não intercalar saída; `errno`/`GetLastError()` já são thread-local.
5. **`delete_routine`:** objetos com `delete_routine` executam seu destrutor na thread dona; `eu_msg_t` copia apenas dados puros, evitando double-free em handles C.

---

## 7. Plano de Implementação da Fase 3 & Critérios de Aceite

| Etapa | Entregáveis | Critério de Aceite |
| :--- | :--- | :--- |
| **3A — Runtime Thread-Safe Base** | `be_os_thread.h/.c`, TLS em alocador (`d_list`, `freeblk_list` + cleanup de thread), `be_w.c` (`collect`), `TempBuff`, `hsieh_tempstr`, `print_*`, `seed1/2`, `rhs_slice_target`, `assign_slice_seq`, `be_task.c`; fix `RHS_Slice`, `localtime_r`/`localtime_s`, locks em `user_file[]`, `be_w.c` console, `be_socket.c`, `open_dll_list`, `c_routine` chunked lock-free, `CallBack()` JIT + stack-local `call_back_arg1..9` | Build verde em `linux-x64`, `windows-x64` e `windows-x86`; `eutest` baseline 100% aprovado em Linux e Windows (`-batch`) |
| **3B — Core Threads, Mailbox, Shared, Canais & Mutexes (`eui` + `euc`)** | `be_thread.h/.c` (`eu_msg_t`, `thread_*` + mailbox, `shared_*` + `shared_add`, `chan_*`, `mutex_*`, `setjmp` erro, `Cleanup` alerta+`ex.err`), opcodes `200..234`, `include/std/thread.e`, clone `fe.st` + rebase de bytecode no `eui`, `struct eu_globals` no `euc` | Exemplo completo Opção C (workers + canal + mailbox + `shared_add` + mutex + erro isolado + alerta `ex.err`) rodando identicamente em `eui` e `euc` (Linux e Windows) |
| **3C — Suíte de Testes, FFI Concorrente & Sanitizers** | `tests/t_threads.e`, `tests/t_mailbox.e`, `tests/t_shared.e`, `tests/t_channels.e`, `tests/t_mutex.e`, `tests/t_thread_errors.e`, `tests/t_thread_tasks.e`, `tests/t_thread_ffi.e` | 100% aprovação em Linux (`eui` + `euc` + TSan/ASan) e Windows (`eui.exe -batch` + cross-translated `.exe` via WSL2) |
