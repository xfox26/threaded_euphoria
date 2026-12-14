# Demos de Threads Nativos (`demo/threads/`)

Exemplos manuais em Euphoria demonstrando a API `include std/thread.e` (MVP v1 — Opção C + `shared_add`).

## Arquivos

1. **`01_hello_threads.ex`** — Esqueleto básico: criação suspensa (`auto_start = 0`) + `thread_start()`, criação imediata (`auto_start = 1`), `procedure` e `function`, snapshot de variáveis globais isoladas por thread e coleta de retorno com `thread_join()`.
2. **`02_mailbox_and_shared.ex`** — Comunicação direta via mailbox (`thread_send` / `thread_recv` / `thread_try_recv`) + contador atômico com `shared_add()` + `shared_get()`/`shared_set()` + `mutex_lock`/`mutex_unlock`.
3. **`03_channels_workers.ex`** — Pool de workers com canais estilo Go (`chan_create`, `chan_send`, `chan_recv`, `chan_close`), thread de log via mailbox, progresso atômico com `shared_add()` e sincronização com mutex.
4. **`04_error_isolation.ex`** — Isolamento de erros em threads filhas (`THREAD_CRASH_ISOLATE`): uma thread filha sofre erro de runtime (divisão por zero / `crash()`) e a thread principal recebe `{JOIN_ERROR, mensagem}` de forma limpa, sem derrubar o processo.
5. **`05_stress_massive_threads.ex`** — Stress test massivo de threads (padrão: **208 threads** no total — 160 threads em 5 ondas de 32 simultâneas + 32 threads simultâneas trocando 16.000 mensagens em canal/mailbox com verificação exata de checksum + 16 threads mistas com falhas isoladas). Aceita `[ondas] [threads_por_onda]` via CLI (ex.: `10 40` para 400+ threads).

## Como Executar

### Linux (Interpretado `eui`)
```bash
./source/build-linux-x64/eui -i ./include demo/threads/01_hello_threads.ex
./source/build-linux-x64/eui -i ./include demo/threads/02_mailbox_and_shared.ex
./source/build-linux-x64/eui -i ./include demo/threads/03_channels_workers.ex
./source/build-linux-x64/eui -i ./include demo/threads/04_error_isolation.ex
./source/build-linux-x64/eui -i ./include demo/threads/05_stress_massive_threads.ex
# Exemplo com carga maior (10 ondas x 40 threads simultaneas = 448 threads no total):
./source/build-linux-x64/eui -i ./include demo/threads/05_stress_massive_threads.ex 10 40
```

### Linux (Traduzido para binário C nativo com `euc`)
```bash
./source/build-linux-x64/euc -i ./include -lib ./source/build-linux-x64/eu.a -o /tmp/demo01 demo/threads/01_hello_threads.ex
/tmp/demo01
```

### Windows (via WSL2 ou PowerShell, sempre usando `-batch` em terminal automatizado)
```bash
cd demo/threads
../../source/build-windows-x64/eui.exe -batch -i ../../include 01_hello_threads.ex
```
