# Changelog — Threaded Euphoria

Todas as alterações relevantes do projeto são registradas aqui em ordem cronológica reversa, em sincronia com `project_docs/ai/CHANGELOG.jsonl` e os commits do Git.

---

## 2026-12-13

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
