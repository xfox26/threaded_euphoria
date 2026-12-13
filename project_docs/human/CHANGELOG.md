# Changelog — Threaded Euphoria

Todas as alterações relevantes do projeto são registradas aqui em ordem cronológica reversa, em sincronia com `project_docs/ai/CHANGELOG.jsonl` e os commits do Git.

---

## 2026-12-13

### Setup Inicial, Git, Bootstrap e Documentação Dual
- **Repositório clonado:** `https://github.com/xfox26/threaded_euphoria` em `/home/doug/threadEU` (base upstream `fdac8fd9`).
- **Git configurado:** `user.name = "Douglas Pereira"`, `user.email = "xfox26@gmail.com"` (local e global).
- **Bootstrap Euphoria instalado:** OpenEuphoria `4.1.0` Linux x64 instalado em `~/.local/opt/euphoria-4.1.0-Linux-x64` com symlinks em `~/.local/bin` e `eu.cfg` corrigido para o caminho local; verificado com execução de script teste (`EUI_BOOTSTRAP_OK`).
- **Configuração permanente para IAs criada:** `AGENTS.md` na raiz do repositório (com symlinks `GEMINI.md` e `CLAUDE.md`) estabelecendo regras de commits automáticos, documentação dual e validação cross-platform.
- **Documentação dual criada:** pastas `project_docs/human/` (português, leitura humana) e `project_docs/ai/` (estruturada para agentes de IA).
- **Pendente para concluir Fase 0:** instalação via `sudo apt-get` de `build-essential`, `ccache`, `mingw-w64` (x64/x86), `zip` e `wget`, seguida dos testes de compilação baseline Linux e Windows.
