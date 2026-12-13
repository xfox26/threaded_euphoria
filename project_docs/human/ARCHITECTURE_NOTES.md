# Notas Arquiteturais — OpenEuphoria & Threading

> Este documento reúne o mapeamento técnico progressivo do código-fonte do OpenEuphoria. Será expandido em profundidade na **Fase 1 (Análise de Viabilidade)**.

## 1. Visão Macro do Repositório

O OpenEuphoria é dividido em duas grandes camadas:

1. **Frontend (escrito em Euphoria — `source/*.e`, `source/*.ex`):**
   - `parser.e`, `scanner.e`, `symtab.e`, `emit.e`, `il.e`: análise léxica/sintática, tabela de símbolos e geração de IL (Intermediate Language).
   - `compile.e`, `c_out.e`, `buildsys.e`, `traninit.e`: tradutor Euphoria-para-C (`euc`), que gera arquivos `.c` ligados contra `eu.a`.
   - `reswords.e`, `keylist.e`, `opnames.e`: palavras reservadas, builtins e opcodes da VM.

2. **Backend / Runtime (escrito em C — `source/be_*.c`, `source/be_*.h`):**
   - `be_execute.c`: loop principal do interpretador de bytecode (VM).
   - `be_runtime.c`: operações em tempo de execução sobre `object` (integers, doubles/atoms, sequences, slicing, append, operações matemáticas).
   - `be_alloc.c`: alocador de memória, gerenciamento de blocos, cache de doubles e liberação.
   - `be_task.c` / `be_task.h`: implementação atual de **multitasking cooperativo** (`task_create`, `task_schedule`, `task_yield`, `task_suspend`, `task_kill`, `task_status`, `task_self`, `task_list`).
   - `be_machine.c`: primitivas `machine_func` / `machine_proc` (interface de baixo nível com SO, memória, etc.).
   - `be_callc.c`: FFI para chamar funções C externas (DLLs / `.so`).
   - `be_symtab.c`, `be_rterror.c`, `be_w.c`, `be_socket.c`, `be_pcre.c`: tabela de símbolos em runtime, tratamento de erros/crash (`ex.err`), I/O/console, sockets e regex.
   - `object.h`, `global.h`, `execute.h`, `symtab.h`: definições fundamentais da representação de valores (`object`, `s1_ptr`, `d_ptr`, refcount `ref`, macros `Ref`/`DeRef`).

## 2. Pontos Críticos a Investigar na Fase 1

1. **Reference Counting (`ref`):** Sequences e doubles (atoms não-inteiros) usam contagem de referências não-atômica em todo o runtime e no código C gerado pelo `euc`. Em threads nativos com memória compartilhada, `Ref`/`DeRef` concorrentes sem atomicidade ou isolamento causam corrupção imediata de heap.
2. **Estado Global da VM e do Runtime:** Variáveis globais em `be_execute.c`, `be_runtime.c`, `be_task.c`, `be_alloc.c` e `SymTab` (incluindo frames/valores de variáveis privadas em chamadas de rotina).
3. **Copy-on-Write em Sequences:** Euphoria tem semântica de valor ("pass-by-value" lógico com cópia preguiçosa via `ref == 1`). Essa característica pode ser uma grande vantagem para segurança entre threads se bem explorada!
4. **C Stack vs Euphoria Call Stack:** Como `be_task.c` alterna contextos atualmente (troca de pilhas virtuais na VM interpretada vs `setjmp`/`longjmp` ou restrições no código traduzido `euc`).
5. **Compatibilidade Linux (`pthread`) e Windows (`Win32 Threads`):** Nota importante observada em `source/Makefile.gnu`: o build Linux já linka `-pthread` (`EPTHREAD=-pthread`), enquanto MinGW (`EMINGW=1`) atualmente define `EPTHREAD=` (vazio).
