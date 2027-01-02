# Euphoria MT — Documentação do Projeto

Bem-vindo à documentação de engenharia do **Euphoria MT** (`1.0.0`, anteriormente `threaded_euphoria`), uma evolução independente de [OpenEuphoria/euphoria](https://github.com/OpenEuphoria/euphoria) mantida em [xfox26/EuphoriaMT](https://github.com/xfox26/EuphoriaMT) ([euphoriamt.org](https://euphoriamt.org) | [docs.euphoriamt.org](https://docs.euphoriamt.org) | [archive.euphoriamt.org](https://archive.euphoriamt.org)).

## Objetivo

Projetar e implementar **suporte a threads nativos** na linguagem Euphoria, buscando:
1. Manter ergonomia e familiaridade próximas ao modelo atual de `tasks` cooperativas da linguagem;
2. Introduzir execução paralela real em múltiplos núcleos do sistema operacional (Linux e Windows);
3. Avaliar a viabilidade de modelos modernos de concorrência inspirados nas **goroutines do Go** (e canais/sincronização) frente à arquitetura real do runtime C do OpenEuphoria.

## Estrutura da Documentação

A documentação do fork é mantida em `project_docs/` (separada de `docs/`, que pertence ao manual upstream do OpenEuphoria) em **dois formatos sincronizados**:

### Leitura Humana (`project_docs/human/`)
- **[BUILD_GUIDE.md](./BUILD_GUIDE.md)** — Setup do ambiente Linux (Debian/WSL2), bootstrap Euphoria 4.1.0, dependências e comandos de compilação para Linux e cross-compile para Windows.
- **[FEASIBILITY_REPORT.md](./FEASIBILITY_REPORT.md)** — Relatório completo da Fase 1: auditoria linha-a-linha do runtime/VM/tradutor, comparação de modelos (1:1 compartilhado vs Go M:N vs Híbrido Isolado+Canais) e proposta de API/arquitetura.
- **[SPEC_PHASE2.md](./SPEC_PHASE2.md)** — Especificação Técnica & API da Fase 2 (base do MVP v1 — expandida na Fase 4A para opcodes `300..347`, `cond_*`, `chan_select`, `shared_freeze`, `pool_*`, auto-attach de threads C estrangeiras e `std/try.e`).
- **[demo/threads/README.md](../../demo/threads/README.md)** — Suíte didática progressiva em inglês com 9 demos (básico → benchmark → GUI Win32 nativa).
- **[ROADMAP.md](./ROADMAP.md)** — Fases do projeto, critérios de aceite e status atual.
- **[ARCHITECTURE_NOTES.md](./ARCHITECTURE_NOTES.md)** — Resumo técnico da arquitetura interna do OpenEuphoria e decisões de design de threading.
- **[CHANGELOG.md](./CHANGELOG.md)** — Histórico cronológico das alterações, validações e decisões.

### Leitura para Agentes de IA (`project_docs/ai/`)
- **[CONTEXT.md](../ai/CONTEXT.md)** — Resumo de alto sinal para onboarding imediato de agentes.
- **[STATE.json](../ai/STATE.json)** — Estado atual legível por máquina (fase, ambiente, status de builds, bloqueios).
- **[ROADMAP.json](../ai/ROADMAP.json)** — Marcos e tarefas estruturados em JSON.
- **[INSIGHTS.md](../ai/INSIGHTS.md)** — Descobertas técnicas indexadas (`INS-NNN`) com evidências e arquivos.
- **[STRUCTURES.md](../ai/STRUCTURES.md)** — Mapa de arquivos críticos, structs C, variáveis globais e subsistemas.
- **[DECISIONS.md](../ai/DECISIONS.md)** — Registros de Decisão Arquitetural (`ADR-NNN`).
- **[CHANGELOG.jsonl](../ai/CHANGELOG.jsonl)** — Registro append-only em JSON Lines sincronizado com os commits.

### Configuração Global Permanente
- **[AGENTS.md](../../AGENTS.md)** (com symlinks `GEMINI.md` e `CLAUDE.md`) — Regras permanentes do projeto carregadas automaticamente por agentes de IA.
- **[EUMT_LSP_DOCS_HANDOFF.md](../EUMT_LSP_DOCS_HANDOFF.md)** — Instruções priorizadas de integração e melhorias de documentação para o repositório `eumt-lsp`.
