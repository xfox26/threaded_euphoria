# Especificação Técnica & API — Fase 2 (MVP v1)

> **Projeto:** `threaded_euphoria`  
> **Status:** Pronta para revisão do usuário (antes de iniciar a Fase 3 — Implementação)  
> **Arquitetura Base:** Modelo Híbrido 3 (`ADR-004` e `ADR-005` aprovados) — Threads OS 1:1 com heaps/globais isolados (`_Thread_local`) + snapshot no spawn + Canais estilo Go + Mutexes + `task_*` cooperativas por thread.  
> **Plataformas Alvo:** Linux (`linux-x64` / `pthreads`) e Windows (`windows-x64`, `windows-x86` / Win32 Threads `-static`).

---

## 1. Decisões Fechadas para a v1 (MVP)

| Decisão | Escolha Aprovada |
| :--- | :--- |
| **Exposição da API** | Biblioteca padrão `include std/thread.e` sobre `machine_func`/`machine_proc` (opcodes `M_*` na faixa `200..225`), sem criar palavras reservadas nem quebrar código legado. |
| **Criação / Início de Thread** | `thread_create(rid, args, auto_start)` cria **suspensa por padrão** (`auto_start = 0`), espelhando `task_create()`; passar `auto_start = 1` inicia imediatamente (1 linha estilo Go). `thread_start(tid)` inicia threads suspensas. Aceita `procedure` e `function`. |
| **Erro Fatal em Thread Filha** | **Captura isolada por padrão** (via `setjmp`/`longjmp` no trampoline da thread filha): registra erro e estado `THREAD_ERROR`, acessível via `thread_join(tid)` e `thread_error(tid)`. Política global configurável (`THREAD_CRASH_ISOLATE` vs `THREAD_CRASH_ABORT`). |
| **Saída da `main` com Threads Pendentes** | Encerra o processo imediatamente, mas **emite alerta no `stderr` E gera `ex.err`** listando as threads pendentes (ID, rotina, estado, tempo de vida e diagnóstico). |
| **Escopo da v1 (MVP)** | **`thread_*`**, **`chan_*`** (buffered/unbuffered, `try_send`/`try_recv`, `close`) e **`mutex_*`**. *(Itens `cond_*`, `shared_*`, `atomic_*`, `chan_select()`, `thread_pool` e `shared_freeze()` ficam planejados para v2 / Fase 4.)* |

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

-- Status de Operações em Canais (chan_send, chan_try_send, chan_recv, chan_try_recv)
public constant
    CHAN_CLOSED = -1, -- Canal foi fechado
    CHAN_EMPTY  =  0, -- Canal vazio (em chan_try_recv)
    CHAN_FULL   =  0, -- Canal cheio (em chan_try_send)
    CHAN_OK     =  1  -- Operação bem-sucedida

-- Status de Retorno do thread_join()
public constant
    JOIN_OK    = 1,   -- Thread terminou normalmente; segundo elemento é o valor retornado (0 para procedure)
    JOIN_ERROR = 0    -- Thread terminou com erro capturado; segundo elemento é a string de erro
```

---

### 2.2 API de Threads (`thread_*`)

#### `public function thread_create(integer rid, sequence args = {}, integer auto_start = 0)` → `atom`
- **Comportamento:**
  - Valida `rid` (deve ser `routine_id` válido de `procedure` ou `function`, não `type`) e a aridade de `args`.
  - Captura um **snapshot profundo** das variáveis de módulo/globais e constantes inicializadas da thread chamadora + empacota `args` no formato neutro `eu_msg_t` (Seção 4.2).
  - Aloca um slot na tabela global de threads com ID único crescente (`1, 2, 3, ...`; `0` é reservado para a thread principal `main`).
  - Se `auto_start = 0` (padrão): cria em estado `THREAD_SUSPENDED` (ainda não dispara thread do SO até `thread_start()`).
  - Se `auto_start != 0`: inicia imediatamente a thread OS e marca estado `THREAD_RUNNING`.
- **Retorno:** `atom tid` (`>= 1`). Em erro de validação (ex.: `rid` inválido ou contagem de argumentos incorreta), dispara `RTFatal` na thread chamadora (ou captura se chamada dentro de uma thread filha).

#### `public function thread_start(atom tid)` → `integer`
- **Comportamento:** Inicia uma thread que estava em `THREAD_SUSPENDED`, disparando a thread OS real (`pthread_create` / `_beginthreadex`).
- **Retorno:** `1` se iniciada com sucesso; `0` se `tid` não existir ou não estiver em `THREAD_SUSPENDED`.

#### `public function thread_join(atom tid)` → `sequence`
- **Comportamento:**
  - Bloqueia a thread atual até que `tid` finalize (se já tiver finalizado, retorna imediatamente).
  - Se `tid` estiver em `THREAD_SUSPENDED` (nunca iniciada), retorna `{JOIN_ERROR, "Cannot join a suspended thread that was never started"}` sem causar deadlock!
  - Se `tid == thread_self()`, retorna `{JOIN_ERROR, "Thread cannot join itself"}`.
  - Faz `pthread_join` / `WaitForSingleObject` + libera recursos do slot após coletar o resultado.
- **Retorno (sem ambiguidade para qualquer tipo retornado pela `function`):**
  - `{JOIN_OK, valor}` — se a rotina terminou normalmente (`valor = 0` para `procedure`, ou o `object` retornado clonado para `function`).
  - `{JOIN_ERROR, mensagem_erro}` — se a rotina terminou com erro fatal capturado (`THREAD_ERROR`) ou erro de join.

#### `public procedure thread_join_all()`
- **Comportamento:** Aguarda o término de **todas** as threads atualmente em `THREAD_RUNNING` (ou já finalizadas aguardando join) diferentes da thread atual, coletando seus handles OS. Não inicia threads `THREAD_SUSPENDED`. Ideal para encerramento limpo antes de sair do `main`.

#### `public function thread_self()` → `atom`
- **Retorno:** `0` na thread principal (`main`); `tid` (`>= 1`) nas threads filhas.

#### `public function thread_status(atom tid)` → `integer`
- **Retorno:** `THREAD_SUSPENDED`, `THREAD_RUNNING`, `THREAD_FINISHED`, `THREAD_ERROR` ou `THREAD_NOT_FOUND`.

#### `public function thread_error(atom tid)` → `sequence`
- **Retorno:** String com a mensagem de erro capturada se `tid` estiver em `THREAD_ERROR` (pode ser chamada antes de `thread_join(tid)`); caso contrário retorna `""`.

#### `public function thread_list()` → `sequence`
- **Retorno:** Sequence de `atom`s contendo os `tid`s de todas as threads não coletadas (incluindo `0` para a `main`, mais threads em `SUSPENDED`, `RUNNING`, `FINISHED` ou `ERROR` ainda não unidas via `thread_join`).

#### `public procedure thread_yield()`
- **Comportamento:** Cede o quantum atual da thread OS ao escalonador do sistema operacional (`sched_yield()` no Linux; `SwitchToThread()` no Windows). *(Não confundir com `task_yield()`, que alterna tasks cooperativas dentro da mesma thread OS.)*

#### `public procedure thread_sleep(atom seconds)`
- **Comportamento:** Suspende apenas a thread OS atual por `seconds` segundos (`>= 0`, suporta frações como `0.05` via `nanosleep` no Linux e `Sleep` no Windows).

#### `public function thread_cpu_count()` → `integer`
- **Retorno:** Quantidade de CPUs lógicas disponíveis no host (`sysconf(_SC_NPROCESSORS_ONLN)` no Linux; `GetSystemInfo` no Windows; mínimo `1`).

#### `public procedure thread_set_crash_policy(integer policy)` / `public function thread_get_crash_policy()` → `integer`
- **Comportamento:** Define ou consulta a política global para erros fatais em threads filhas (`THREAD_CRASH_ISOLATE = 0` padrão, ou `THREAD_CRASH_ABORT = 1`).

---

### 2.3 API de Canais Estilo Go (`chan_*`)

Canais transportam qualquer `object` Euphoria (`integer`, `atom`, `sequence` aninhada arbitrariamente) com isolamento total de memória entre threads.

#### `public function chan_create(integer capacity = 0)` → `atom`
- **Comportamento:**
  - `capacity = 0` (padrão): **canal unbuffered (síncrono / rendezvous)** — `chan_send` bloqueia até um `chan_recv` parear, e vice-versa (exatamente como `make(chan T)` em Go).
  - `capacity > 0`: **canal buffered (FIFO ring buffer)** — `chan_send` só bloqueia quando `len == capacity`; `chan_recv` só bloqueia quando `len == 0`.
- **Retorno:** Handle numérico `atom ch` (`>= 1`).

#### `public function chan_send(atom ch, object val)` → `integer`
- **Comportamento:** Empacota `val` em `eu_msg_t` e envia no canal `ch`. Bloqueia se cheio (ou aguardando receptor em canal unbuffered). Se o canal já estiver fechado (ou for fechado enquanto bloqueado), libera a mensagem e retorna `CHAN_CLOSED` (`-1`).
- **Retorno:** `CHAN_OK` (`1`) ou `CHAN_CLOSED` (`-1`).

#### `public function chan_try_send(atom ch, object val)` → `integer`
- **Comportamento:** Versão não-bloqueante de `chan_send`. Em canal buffered com espaço livre (ou canal unbuffered com receptor já esperando), entrega imediatamente e retorna `CHAN_OK` (`1`). Caso contrário retorna `CHAN_FULL` (`0`) ou `CHAN_CLOSED` (`-1`).

#### `public function chan_recv(atom ch)` → `sequence`
- **Comportamento:** Bloqueia até haver um valor disponível em `ch` ou o canal ser fechado e drenado. Desempacota `eu_msg_t` no heap local da thread receptora.
- **Retorno:** `{CHAN_OK, val}` (`{1, val}`) se recebeu um valor, ou `{CHAN_CLOSED, 0}` (`{-1, 0}`) se o canal foi fechado e não há mais itens pendentes (espelhando `val, ok := <-ch` do Go).

#### `public function chan_try_recv(atom ch)` → `sequence`
- **Comportamento:** Versão não-bloqueante de `chan_recv`.
- **Retorno:** `{CHAN_OK, val}`, `{CHAN_EMPTY, 0}` ou `{CHAN_CLOSED, 0}`.

#### `public procedure chan_close(atom ch)`
- **Comportamento:** Marca o canal como fechado (idempotente) e acorda todas as threads bloqueadas em `chan_send` / `chan_recv`. Itens já presentes no buffer ainda podem ser drenados por `chan_recv` antes de começar a retornar `{CHAN_CLOSED, 0}` (idêntico ao Go!).

#### `public function chan_is_closed(atom ch)` → `integer`
- **Retorno:** `1` se fechado, `0` se aberto.

#### `public function chan_len(atom ch)` → `integer` / `public function chan_cap(atom ch)` → `integer`
- **Retorno:** Número de mensagens atualmente no buffer / capacidade configurada do canal.

#### `public procedure chan_destroy(atom ch)`
- **Comportamento:** Fecha o canal (se ainda aberto), descarta mensagens restantes e marca o handle para liberação segura via contagem de referência interna (`refcount` atômico do handle — só dá `free` quando nenhuma thread estiver dentro de uma chamada bloqueada em `ch`).

---

### 2.4 API de Mutexes (`mutex_*`)

#### `public function mutex_create()` → `atom`
- Cria um mutex nativo (não-recursivo) e retorna handle `atom mtx` (`>= 1`).

#### `public procedure mutex_lock(atom mtx)`
- Adquire o lock (bloqueante).

#### `public function mutex_trylock(atom mtx)` → `integer`
- Tenta adquirir o lock sem bloquear; retorna `1` se adquiriu, `0` se ocupado.

#### `public procedure mutex_unlock(atom mtx)`
- Libera o lock.

#### `public procedure mutex_destroy(atom mtx)`
- Libera os recursos do mutex (exige que o mutex não esteja travado/em uso).

---

### 2.5 Exemplos de Uso (Ergonomia Real)

#### Exemplo A — Worker Pool com Canais (estilo Go) + `auto_start = 1`
```euphoria
include std/io.e
include std/thread.e

function worker(integer id, atom jobs, atom results)
    integer processed = 0
    while 1 do
        sequence msg = chan_recv(jobs)
        if msg[1] != CHAN_OK then
            exit -- canal fechado e drenado
        end if
        integer n = msg[2]
        chan_send(results, {id, n, n * n})
        processed += 1
    end while
    return processed
end function

atom jobs = chan_create(16)
atom results = chan_create(16)

-- Cria e já inicia 4 threads (3º parâmetro = 1)
sequence workers = {}
for i = 1 to 4 do
    workers = append(workers, thread_create(routine_id("worker"), {i, jobs, results}, 1))
end for

for n = 1 to 10 do
    chan_send(jobs, n)
end for
chan_close(jobs)

for n = 1 to 10 do
    sequence r = chan_recv(results)
    printf(1, "Worker %d calculou %d^2 = %d\n", r[2])
end for

for i = 1 to length(workers) do
    sequence j = thread_join(workers[i])
    printf(1, "Worker %d status=%d processados=%d\n", {i, j[1], j[2]})
end for
```

#### Exemplo B — Criação Suspensa (`auto_start = 0`) + Captura de Erro Isolado
```euphoria
include std/io.e
include std/thread.e

procedure tarefa_que_falha(integer x)
    integer y = 10 / x -- divisão por zero!
    ? y
end procedure

atom t = thread_create(routine_id("tarefa_que_falha"), {0}) -- criada suspensa
? thread_status(t) -- THREAD_SUSPENDED (0)
thread_start(t)

sequence res = thread_join(t)
if res[1] = JOIN_ERROR then
    printf(1, "Erro capturado sem derrubar o app: %s\n", {res[2]})
end if
```

---

## 3. Opcodes `machine_func` / `machine_proc` (`source/execute.h`)

O maior `M_*` upstream atual é `M_MACHINE_INFO = 106` (`source/execute.h:454`). Reservamos a faixa **`200..225`** para manter zero conflito com evoluções futuras do OpenEuphoria upstream:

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
| `211` | `M_THREAD_CRASH_POLICY` | `func` | `policy` (ou `-1` para apenas ler) | `integer` (política atual) |
| `212` | `M_CHAN_CREATE` | `func` | `capacity` | `atom ch` |
| `213` | `M_CHAN_SEND` | `func` | `{ch, val}` | `integer` (`CHAN_OK`/`CHAN_CLOSED`) |
| `214` | `M_CHAN_TRY_SEND` | `func` | `{ch, val}` | `integer` (`CHAN_OK`/`CHAN_FULL`/`CHAN_CLOSED`) |
| `215` | `M_CHAN_RECV` | `func` | `ch` | `{CHAN_OK\|CHAN_CLOSED, val\|0}` |
| `216` | `M_CHAN_TRY_RECV` | `func` | `ch` | `{CHAN_OK\|CHAN_EMPTY\|CHAN_CLOSED, val\|0}` |
| `217` | `M_CHAN_CLOSE` | `proc` | `ch` | — |
| `218` | `M_CHAN_IS_CLOSED` | `func` | `ch` | `integer` (`1`/`0`) |
| `219` | `M_CHAN_LEN` | `func` | `ch` | `integer` |
| `220` | `M_CHAN_CAP` | `func` | `ch` | `integer` |
| `221` | `M_CHAN_DESTROY` | `proc` | `ch` | — |
| `222` | `M_MUTEX_CREATE` | `func` | `0` | `atom mtx` |
| `223` | `M_MUTEX_LOCK` | `proc` | `mtx` | — |
| `224` | `M_MUTEX_TRYLOCK` | `func` | `mtx` | `integer` (`1`/`0`) |
| `225` | `M_MUTEX_UNLOCK` | `proc` | `mtx` | — |
| `226` | `M_MUTEX_DESTROY` | `proc` | `mtx` | — |

---

## 4. Design Interno do Runtime C

### 4.1 Camada de Abstração OS (`source/be_os_thread.h` / `source/be_os_thread.c`)

Abstração mínima, sem dependências externas (compilada com `-pthread` no Linux e `-D_WIN32_WINNT=0x0600 -static` no MinGW-w64):

| Primitiva | Linux / POSIX | Windows (`_WIN32`, MinGW `14-win32`) |
| :--- | :--- | :--- |
| `eu_os_thread_t` | `pthread_t` | `HANDLE` (criado com `_beginthreadex`, fechado com `CloseHandle`) |
| `eu_os_mutex_t` | `pthread_mutex_t` | `CRITICAL_SECTION` (para `mutex_trylock` / `mutex_*` e condvars; ou `SRWLOCK` — `SRWLOCK` tem `TryAcquireSRWLockExclusive`, `SleepConditionVariableSRW`, init estático `SRWLOCK_INIT` e zero `Delete`!) |
| `eu_os_cond_t` | `pthread_cond_t` | `CONDITION_VARIABLE` (`CONDITION_VARIABLE_INIT`, `SleepConditionVariableSRW`, `WakeConditionVariable`, `WakeAllConditionVariable`) |
| `eu_os_yield()` | `sched_yield()` | `SwitchToThread()` |
| `eu_os_sleep(double s)` | `nanosleep()` | `Sleep((DWORD)(s * 1000.0))` |
| `eu_os_cpu_count()` | `sysconf(_SC_NPROCESSORS_ONLN)` | `GetSystemInfo(&si); si.dwNumberOfProcessors` |
| TLS | `_Thread_local` (C11) | `_Thread_local` (C11, validado em x64 e x86) |
| Atomics | `<stdatomic.h>` | `<stdatomic.h>` |

> **Nota sobre `SRWLOCK` no Windows:** `SRWLOCK` suporta `AcquireSRWLockExclusive`, `TryAcquireSRWLockExclusive`, `ReleaseSRWLockExclusive` e integra diretamente com `SleepConditionVariableSRW`. Além disso, pode ser inicializado estaticamente com `SRWLOCK_INIT` (sem risco de corrida na inicialização de mutexes globais do runtime!).

---

### 4.2 Formato Neutro de Transferência (`eu_msg_t` — Zero Ponteiros Entre Heaps!)

Como cada thread tem seu próprio `d_list` (slabs de `struct d`) e `freeblk_list` (no Windows `MANAGED_MEM`), **nenhum ponteiro de heap Euphoria (`s1_ptr`/`d_ptr`) pode cruzar de uma thread para outra** — caso contrário, quando a thread remetente encerrasse e destruísse seus slabs, a thread receptora teria *use-after-free*!

**Solução (`ADR-008`):** Um container neutro `eu_msg_t` alocado diretamente no heap do sistema (`calloc`/`malloc`/`free` brutos, **fora** de `d_list` e `freeblk_list`):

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
        intptr_t  i;      // EU_WIRE_INT
        eudouble  d;      // EU_WIRE_DBL
        struct {
            size_t len;
            size_t first_child; // índice no vetor plano nodes[]
        } seq;            // EU_WIRE_SEQ
    } v;
} eu_wire_node_t;

typedef struct eu_msg {
    eu_wire_node_t *nodes; // vetor plano contíguo (1 única alocação malloc + crescimento exponencial)
    size_t count;
    size_t cap;
} eu_msg_t;
```

**Por que esse vetor plano iterativo é sensacional:**
1. **1 única alocação/liberação** por mensagem (`free(msg->nodes); free(msg);`) — excelente localidade de cache!
2. **100% iterativo** (usa pilha explícita auxiliar, sem recursão C — impossível estourar a pilha C com sequences profundamente aninhadas).
3. **Sem ciclos:** Euphoria é orientado a valores; todo `object` é uma DAG/árvore finita.
4. **Sobrevive ao fim da thread remetente:** uma thread pode enviar 100 mensagens num canal buffered e terminar imediatamente; a thread receptora desempacota tudo com segurança total depois.
5. **Reutilizado em todos os pontos de fronteira:** `args` do `thread_create`, snapshot de globais do pai, `chan_send`/`chan_recv`, e valor de retorno no `thread_join`!

---

### 4.3 Protocolo de Canais (`be_thread.c`)

Cada canal possui:
- `eu_os_mutex_t lock;`
- `eu_os_cond_t can_send;`
- `eu_os_cond_t can_recv;`
- `eu_os_cond_t rendezvous_ack;` (usado quando `cap == 0`)
- `int closed;`
- `size_t cap, len, head, tail;`
- `eu_msg_t **ring;` (quando `cap > 0`)
- Para `cap == 0` (unbuffered): `eu_msg_t *handoff_slot; int has_sender; int waiting_receivers; int handoff_taken;`
- `_Atomic int refcount;` (permite `chan_destroy()` seguro sem UAF enquanto alguma thread ainda sai do `wait`).

**Regras semânticas idênticas ao Go:**
- `chan_send` em canal fechado → retorna `CHAN_CLOSED` (`-1`).
- `chan_recv` em canal fechado com `len > 0` → drena e retorna `{CHAN_OK, val}`.
- `chan_recv` em canal fechado com `len == 0` → retorna `{CHAN_CLOSED, 0}`.
- `chan_close` acorda **todas** as condvars (`broadcast`) para nenhum sender/receiver ficar preso eternamente.

---

### 4.4 Captura Isolada de Erros (`setjmp`/`longjmp`) em Threads Filhas

- TLS por thread:
  ```c
  _Thread_local jmp_buf *eu_thread_err_jmp = NULL;
  _Thread_local char     eu_thread_err_msg[512];
  _Thread_local int      eu_thread_is_worker = 0;
  ```
- No trampoline de entrada da thread filha (`eu_worker_entry`):
  ```c
  jmp_buf err_env;
  eu_thread_err_jmp = &err_env;
  if (setjmp(err_env) == 0) {
      // executa rotina Euphoria (eui ou euc)
      // se function, empacota valor de retorno em entry->ret_msg
      // marca status = THREAD_FINISHED
  } else {
      // erro fatal capturado!
      // copia eu_thread_err_msg (com nome da rotina/linha se disponível) para entry->err_msg
      // marca status = THREAD_ERROR
  }
  eu_thread_err_jmp = NULL;
  // limpa heap/TLS da thread filha (eu_vm_destroy / eu_globals_destroy / d_list slabs)
  ```
- Hooks nos dois pontos de erro fatal do runtime:
  1. `CleanUpError_va()` (`source/be_rterror.c:1516`) — interpretador `eui`.
  2. `SimpleRTFatal()` (`source/be_runtime.c:565`) — tradutor `euc`.
  - Se `eu_thread_is_worker && eu_thread_err_jmp != NULL && crash_policy == THREAD_CRASH_ISOLATE`:
    - Formata a mensagem de erro (e nome do arquivo/linha via `Locate(tpc)` no `eui`, ou `last_traced_line` no `euc`) em `eu_thread_err_msg`.
    - Executa `longjmp(*eu_thread_err_jmp, 1);` — **não** fecha arquivos globais, **não** chama `Cleanup(1)` e **não** derruba o processo!
  - Se `crash_policy == THREAD_CRASH_ABORT` (ou erro na thread principal `main`):
    - Adquire mutex global de crash, grava `ex.err` normalmente e encerra o processo com código `1`.

---

### 4.5 Saída da `main` com Threads Pendentes (Alerta + `ex.err`)

No início de `Cleanup(int status)` (`source/be_runtime.c:5697`), **quando executado pela thread principal (`eu_thread_self_id() == 0`) e `status == 0`** (término normal da `main`):
1. Chama `eu_thread_check_pending_on_exit()`.
2. Sob o lock da tabela de threads, verifica se há qualquer thread filha em estado `THREAD_RUNNING` (ainda executando!).
   *(Threads em `THREAD_FINISHED` ou `THREAD_ERROR` já terminaram; threads em `THREAD_SUSPENDED` nunca foram iniciadas — opcionalmente podem ser listadas como nota informativa se houver alguma `RUNNING`.)*
3. Se houver `pending_count > 0`:
   - Emite alerta claro no `stderr`:
     ```
     WARNING: Main thread terminated with 2 active worker thread(s) still running!
     --> See ex.err
     ```
   - Grava `ex.err` (respeitando `TempErrName`) contendo:
     - Cabeçalho relatando encerramento da `main` com threads ativas pendentes;
     - Tabela detalhada de cada thread pendente: `tid`, nome da rotina (`routine_name`), estado (`RUNNING` / `SUSPENDED`), tempo decorrido desde o início (`elapsed`), e contagem total de canais/mutexes abertos;
     - Instrução recomendando uso de `thread_join()` ou `thread_join_all()`.
   - Prossegue com o encerramento imediato do processo (usando `_exit(status ? status : 1)` ou `exit(...)` — nota técnica importante: se há threads OS ainda ativas, chamar `FreeLibrary`/`dlclose` em DLLs ou `exit()` rodando destrutores enquanto workers ainda rodam pode causar crash secundário; encerrar com código não-zero via `_exit(1)` após dar `fflush(NULL)` e fechar `ex.err` garante saída limpa e imediata!).

---

## 5. Isolamento TLS: Interpretador (`eui`) vs Tradutor (`euc`)

### 5.1 Interpretador (`eui` — `be_execute.c`, `be_symtab.c`)
- **Snapshot imutável da IL:** Em `start_backend()` (`be_machine.c`), mantemos a informação do `SymTabLen` e ponteiro base da thread principal.
- **Ao criar thread filha (`eu_vm_clone_for_thread`):**
  1. Na thread pai (no momento do `thread_create`), serializa para `eu_msg_t` o vetor de todos os `fe.st[i].obj` cujo `scope` é global/local/public/export ou `mode == M_CONSTANT` (ou seja, tudo que NÃO é `S_PRIVATE`/`S_LOOP_VAR`/`M_TEMP`).
  2. Na inicialização da thread filha:
     - Aloca novo `fe.st` (`SymTabLen` entradas) copiando metadados (`name`, `token`, `scope`, `mode`, `file_no`, `num_args`, `stack_space`, etc.).
     - Reconstrói links internos (`next`, `next_in_block`, `temps`, `block`) rebasados para o novo `fe.st`.
     - Desempacota cada `obj` global/constante do snapshot para o heap local da filha; inicializa privates/temps com `NOVALUE`, `resident_task = -1`, `saved_privates = NULL`.
     - Clona cada array `sub->u.subp.code` (comprimento em `code[-1]`) rebasando operandos `symtab_ptr` de `parent_st` → `child_st` e saltos internos de `parent_code` → `child_code`.
     - Clona `e_routine[]` rebasando cada ponteiro para `child_st` (assim `rid` passado pelo pai resolve 1:1 na filha!).
     - Inicializa `expr_stack` (`InitStack`) e `tcb` (`InitTask()`) locais da filha.
     - Chama `do_exec()` com um trampoline local de 4 words `[PROC, target_sub, args..., CALL_BACK_RETURN]` (sem usar os globais `call_back_arg1..9`!).
- **Vantagem gigante:** **ZERO mudanças nos ~150 opcodes do loop `do_exec()`!** Todas as 5 instruções automodificáveis operam exclusivamente no `code` privado da thread.

### 5.2 Tradutor (`euc` — `compile.e`, `c_decl.e`, `include/euphoria.h`)
- **Agrupamento de globais de módulo e literais:**
  - Todas as variáveis emitidas por `DeclareFileVars()` (`c_decl.e:786-822`) + literais não-inteiros (`_5`, `_10`, ...) passam a ser campos `object` de `struct eu_globals` em `init-.c` / `main-.h`.
  - `_Thread_local struct eu_globals *eu_g = &eu_g_main;`
  - Em `main-.h`, cada símbolo emite `#define _12foo (eu_g->_12foo)` (e literais `#define _5 (eu_g->_5)`).
  - `eu_startup()` recebe `(&eu_g_main, sizeof(struct eu_globals) / sizeof(object))` para registrar a tabela de globais no runtime.
  - Em `thread_create()`: a thread pai serializa `((object *)eu_g)[0 .. count-1]` em `eu_msg_t`; a thread filha aloca seu `struct eu_globals`, desempacota todos os slots no seu heap local, aponta seu `_Thread_local eu_g` para ele, chama `InitTask()` e invoca `_00[rid].addr(arg1, ...)`!
- **Eliminação dos 10 scratch globals em `compile.e:7475-7509`:**
  - `temp_d`, `temp_dbl`, `peek*_addr` (5), `poke*_addr` (5) passam a ser `_Thread_local` (1 palavra-chave adicionada na declaração em `compile.e`!).
- **Eliminação dos hidden-arg globals (`be_runtime.c` / `include/euphoria.h`):**
  - `rhs_slice_target`, `assign_slice_seq`, `insert_pos` passam a `_Thread_local`.
- **Chamada de `function` ou `procedure` com até 12+ argumentos no tradutor:**
  - Reaproveita o mecanismo de `_00[rid].addr` (já usado por `call_task` em `be_task.c:207-379`), capturando o `object` retornado quando `is_func` (ou sempre capturando se a função C retornar `object`, já que todas as `function` traduzidas retornam `object` e `procedure` traduzidas retornam `int` `0` — verificável por `_00[rid]` ou flag na `struct routine_list`!).

### 5.3 Hardening Thread-Safe do Runtime Base (Fase 3A)
Antes de ativar criação de threads, preparamos o runtime base com zero regressão:
1. **`_Thread_local` (zero contenção):**
   - `be_alloc.c`: `d_list`, `double_blocks`, `double_blocks_allocated`, `freeblk_list[14]` (Win), `cache_size` (Win), `low_on_space`.
   - `be_w.c`: `collect`, `collect_next`, `collect_free` (torna `sprintf()` 100% paralelo e lock-free!).
   - `be_machine.c`: `TempBuff[TEMP_SIZE]`.
   - `be_runtime.c`: `rhs_slice_target`, `assign_slice_seq`, `insert_pos`, `hsieh_tempstr/size`, `print_chars/lines/width/start/pretty/level/file/show_ascii`, `seed1/seed2/rand_was_set`, `setran::src`.
   - `be_task.c`: `tcb`, `tcb_size`, `current_task`, `rt_first/ts_first`, `clock_stopped`, `id_wrap`, `next_task_id`, `save_clock`, `stale_task`, `earliest_task`, `code[3]` (habilitando `task_*` cooperativas independentes por thread!).
   - `be_execute.c` / `be_symtab.c`: `fe`, `expr_stack/max/limit/top`, `stack_size`, `tpc`, `SymTabLen`, `Executing`, `TopLevelSub`, `e_routine`, `e_cleanup`, `e_routine_next`, `e_routine_size`, `last_s/start/end`.
2. **Fixes de bugs e locks compartilhados:**
   - `be_runtime.c:3466-3481` (`RHS_Slice`): remover escrita temporária de `NOVALUE` em sequências `ref > 1`; iterar por contador `length`.
   - `be_runtime.c`: proteger `user_file[]` com mutex e desativar/proteger cache `last_r/w_file_no/ptr`; trocar `localtime()` por `localtime_r` / `localtime_s`; proteger `DeleteRoutine` (`rt00[i].cleanup`).
   - `be_w.c`: proteger `expanded_string` e chamadas de console/stdout com mutex de console.
   - `be_machine.c` / `be_callc.c`: proteger `open_dll_list`, `c_routine[]`, `CallBack()` e `crash_list` com mutex; trocar `localtime()` em `Dir()`.
   - `be_socket.c`: sincronizar `eusock_wsastart()` no Windows; migrar `gethostbyname`/`gethostbyaddr`/`getservbyname`/`getservbyport`/`inet_ntoa` para variantes reentrantes no POSIX.

---

## 6. Plano de Implementação da Fase 3 & Critérios de Aceite

| Etapa | Entregáveis | Critério de Aceite |
| :--- | :--- | :--- |
| **3A — Runtime Thread-Safe Base** | `be_os_thread.h/.c`, TLS em alocador/scratch/`collect`/`be_task`/runtime, fix `RHS_Slice`, locks I/O/Socket/FFI | Build verde em `linux-x64`, `windows-x64` e `windows-x86`; `eutest` baseline 100% aprovado em Linux e Windows (`-batch`) |
| **3B — Core Threads, Canais & Mutexes (`eui` + `euc`)** | `be_thread.h/.c` (`eu_msg_t`, `thread_*`, `chan_*`, `mutex_*`, `setjmp` erro, `Cleanup` alerta+`ex.err`), opcodes `200..226`, `include/std/thread.e`, clone `fe.st` no `eui`, `struct eu_globals` no `euc` | Worker pool com canais, `auto_start=0/1`, `thread_join` com retorno de `function`, mutexes, erro isolado e alerta+`ex.err` na saída funcionando identicamente em `eui` e `euc` (Linux e Windows) |
| **3C — Suíte de Testes & Sanitizers** | `tests/t_threads.e`, `tests/t_channels.e`, `tests/t_mutex.e`, `tests/t_thread_errors.e`, `tests/t_thread_tasks.e` | 100% aprovação em Linux (`eui` + `euc`), verificação com ThreadSanitizer/ASan no Linux, e 100% aprovação no Windows (`eui.exe -batch` + cross-translated `.exe` via WSL2) |

---

## 7. Pontos para Revisão do Usuário

Antes de iniciarmos a **Fase 3A**, por favor confirme se está tudo de acordo com o que você imaginou — em especial:
1. O retorno estruturado de `thread_join(tid)` → `{JOIN_OK, valor}` / `{JOIN_ERROR, msg}` e de `chan_recv(ch)` → `{CHAN_OK, valor}` / `{CHAN_CLOSED, 0}` (evita ambiguidade quando uma função retorna `0` ou `-1`).
2. O comportamento de `Cleanup()` ao sair da `main` com threads ativas: emite alerta no `stderr`, grava `ex.err` listando as threads pendentes e encerra imediatamente com código de saída `1`.
3. A lista de funções do MVP v1 (`thread_*`, `chan_*`, `mutex_*`) em `include/std/thread.e`.
