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

### Fase 1 — Análise Profunda de Viabilidade & Arquitetura *(Pronta para iniciar)*
- [ ] Mapear toda a implementação atual de `tasks` cooperativas (`be_task.c`, `be_task.h`, opcodes, `compile.e`, `parser.e`)
- [ ] Auditar estado global da VM interpretada (`be_execute.c`, `be_runtime.c`, `be_machine.c`, `be_symtab.c`, `be_rterror.c`)
- [ ] Auditar modelo de memória e reference counting (`object.h`, `be_alloc.c`, `Ref`/`DeRef`, cache de doubles, copy-on-write em sequences)
- [ ] Auditar tradutor Euphoria-to-C (`compile.e`, código C gerado e biblioteca `eu.a`)
- [ ] Comparar modelos arquiteturais:
  - **Opção A:** Threads nativos 1:1 com estado compartilhado protegido (refcount atômico + locks / TLS)
  - **Opção B:** Isolates / Actors (heaps isolados + passagem de mensagens / canais estilo Go)
  - **Opção C:** Modelo híbrido M:N (scheduler de goroutines sobre pool de threads OS)
- [ ] Produzir Relatório de Viabilidade e ADRs (Architecture Decision Records) com recomendação técnica detalhada

### Fase 2 — Especificação da API e Design Técnico
- [ ] Definir API da linguagem (compatível/alinhada com `task_*` + primitivas de thread, canais/mutexes/atomics)
- [ ] Definir estratégia de thread-safety no runtime C (interpretador `eui` e código traduzido `euc`)
- [ ] Definir plano incremental de implementação e suíte de testes de concorrência

### Fase 3 — Protótipo e Implementação Incremental
- [ ] Camada de abstração de threads/sincronização multiplataforma (POSIX `pthreads` no Linux + Win32 Threads no Windows)
- [ ] Thread-safety dos subsistemas críticos identificados na Fase 1
- [ ] Implementação das novas primitivas na VM, parser, tradutor e biblioteca padrão
- [ ] Testes de estresse, corrida de dados (TSan/Helgrind no Linux) e validação cruzada no Windows
