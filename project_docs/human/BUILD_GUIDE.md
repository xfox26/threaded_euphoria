# Guia de Compilação (Linux Nativo & Windows Cross-Compile)

## Ambiente Base

- **Sistema Operacional:** Debian GNU/Linux 13 (`trixie`) sobre WSL2 (`x86_64`)
- **Repositório local:** `/home/doug/threadEU`
- **Branch base:** `master` (commit upstream inicial: `fdac8fd9`)

---

## 1. Ferramentas e Dependências

> **Toolchain padrão & legado:** **Open Watcom**, **DOS** e **Windows 95/98/ME** **não são mais suportados** no Threaded Euphoria. O compilador padrão agora é **GCC** (Linux) e **MinGW-w64 / GCC** (Windows).

### 1.0 Uso Nativo do `euc` (sem compilar o Threaded Euphoria do fonte)

Para quem apenas baixou uma release pronta e quer traduzir programas com `euc`:

#### Windows (`windows-x64` / `windows-x86`) — MinGW-w64 (GCC)
O runtime Windows usa threads nativas Win32 (`_beginthreadex`, `SRWLOCK`, `CONDITION_VARIABLE`), portanto **não** é necessário `winpthreads`, `make` nem MSVC (`cl.exe`). Para compatibilidade total com o `eu.a` oficial, use **MinGW-w64 GCC 14** com runtime **`msvcrt`** (não `ucrt`) e modelo **`win32`**:

1. **WinLibs (mais simples, standalone):** baixe um build **MinGW-w64 + GCC (MSVCRT, GCC 14.x)** em [winlibs.com](https://winlibs.com/) e extraia em um caminho **sem espaços**, ex.: `C:\mingw64` (64-bit) ou `C:\mingw32` (32-bit).
2. **MSYS2:** instale o [MSYS2](https://www.msys2.org/) e rode no shell MSYS2:
   ```bash
   # windows-x64
   pacman -S --needed mingw-w64-x86_64-gcc
   # windows-x86 (opcional)
   pacman -S --needed mingw-w64-i686-gcc
   ```
   Os binários ficam em `C:\msys64\mingw64\bin` (ou `C:\msys64\mingw32\bin`).
3. Adicione a pasta `bin\` do MinGW-w64 e `<eu_root>\bin` ao `PATH` do Windows, abra um **novo** terminal e teste:
   ```bat
   gcc --version
   euc.exe -v
   euc.exe -batch -con meu_programa.ex
   ```
   > **Dica:** para alternar entre x64 e x86 na mesma máquina, passe `-gcc <caminho>\gcc.exe` (ou `-cc-prefix`) ao `euc.exe`. Em scripts, passe sempre **`-batch`**.

#### Linux (GCC nativo)
| Distribuição | Comando |
| :--- | :--- |
| Debian / Ubuntu | `sudo apt-get update && sudo apt-get install -y gcc libc6-dev` |
| Fedora / RHEL | `sudo dnf install -y gcc` |
| Arch Linux | `sudo pacman -S --needed gcc` |

### 1.1 Bootstrap do OpenEuphoria (Euphoria 4.1.0 Linux x64)

O frontend do OpenEuphoria (interpretador `eui`, tradutor `euc`, binder e utilitários) é escrito na própria linguagem Euphoria. Por isso, é necessário um binário pré-compilado para o processo de bootstrap.

- **Origem:** `https://github.com/OpenEuphoria/euphoria/releases/download/4.1.0/euphoria-4.1.0-Linux-x64-57179171dbed.tar.gz`
- **Local instalado:** `~/.local/opt/euphoria-4.1.0-Linux-x64/`
- **Symlinks:** `~/.local/bin/{eui,euc,eub,eubind,eushroud,eudis,eudist,eutest,...}` e `eu.cfg` ajustado para o caminho local.
- **Verificação:**
  ```bash
  export PATH="$HOME/.local/bin:$PATH"
  eui -v
  ```

### 1.2 Pacotes do Sistema (Debian 13 / apt) — **Instalados e Verificados**

```bash
sudo apt-get update
sudo apt-get install -y \
  build-essential \
  ccache \
  binutils-mingw-w64-x86-64 \
  gcc-mingw-w64-x86-64 \
  binutils-mingw-w64-i686 \
  gcc-mingw-w64-i686 \
  zip \
  wget
```

Versões verificadas neste ambiente:
- `gcc (Debian 14.2.0-19) 14.2.0`
- `GNU Make 4.4.1`
- `ccache 4.11.2`
- `x86_64-w64-mingw32-gcc (GCC) 14-win32` + `GNU windres 2.44`
- `i686-w64-mingw32-gcc (GCC) 14-win32` + `GNU windres 2.44`

> **Compatibilidade GCC 14 (commit `0b9e2ea2`):** O GCC 14 passou a tratar `-Wincompatible-pointer-types`, `-Wint-conversion`, `-Wimplicit-int` e `-Wimplicit-function-declaration` como erros por padrão. Foram aplicadas 3 correções mínimas upstream-safe em `source/be_pcre.c`, `source/be_rterror.c` e `source/compile.e` para compilação limpa tanto em Linux quanto em Windows.
>
> **IMPORTANTE — Fixação da Versão do Compilador (Performance & Reprodutibilidade):**
> Não altere a versão do GCC / MinGW-w64 acidentalmente entre builds ou no CI (`ubuntu-24.04` usa GCC `13.3` / MinGW `13-win32`, enquanto Debian 13 `trixie` usa GCC `14.2` / MinGW `14-win32`). Em benchmarks controlados (`v4.2.0-threaded.3` vs `v4.2.0-threaded.5`), apenas a diferença **GCC 14 → GCC 13** respondeu por:
> - `linux-x64 eui`: **~53%** da queda em `std_map_put_get_remove`, **~70%** em `pcre_regex_find_captures` e **~100%** em `pcre_regex_parse`;
> - `windows-x86 eui.exe`: redução de `.text` (`3.62 → 3.07 MiB`) e mudança de dispatch em `do_exec` (`407 → 437` `jmp *`), contribuindo para **+4.6% a +8.2%** de regressão geral em todas as suítes `windows-x86 eui`.
>
> **Política:** Mantenha **`GCC 14` + `MinGW-w64 14-win32`** como baseline oficial (local e CI via container `debian:trixie` ou pacote `gcc-14` explícito). Sempre compare benchmarks apenas entre binários compilados com a **mesma versão de compilador**. Qualquer upgrade futuro (ex.: `GCC 15` ou `Clang/LLVM`) deve passar primeiro por um benchmark A/B completo (`ST-01..ST-08`, `PAR-*`, `RT-*`) e verificação C23 (`-std=gnu23`).

---

## 2. Comandos de Compilação

### Fluxo Recomendado — `build.mak` (sem race conditions paralelas)

> **Importante:** Ao usar `build.mak` com `-j$(nproc)`, execute primeiro a etapa de `eubin` (uma única vez) e depois cada alvo top-level (`config-*.gnu`, `library`, `backend`, `interpreter`, `translator`, `tools`) em sequência mantendo `-j$(nproc)` dentro de cada comando. Chamar vários alvos top-level simultaneamente em um único `make -j` pode causar race condition em `config.gnu` e na concatenação de `init-.c`.

```bash
cd /home/doug/threadEU/source
export PATH="$HOME/.local/bin:$PATH"

# 0) Bootstrap nativo eubin (executar uma vez)
make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 eubin

# 1) Linux x64
make -f build.mak PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-linux-x64.gnu
for t in library shared-library debug-library debug-shared-library backend interpreter translator tools; do
  make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done

# 2) Windows x64 (cross-compile via x86_64-w64-mingw32-gcc)
make -f build.mak PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-windows-x64.gnu
for t in library backend interpreter translator tools; do
  make -f build.mak -j$(nproc) PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 "$t"
done

# 3) Windows x86 (cross-compile via i686-w64-mingw32-gcc)
make -f build.mak PLATFORM=windows-x86 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 config-windows-x86.gnu
make -f build.mak -j$(nproc) PLATFORM=windows-x86 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library
```

### Recompilação Incremental Rápida (após editar `.c`/`.h`)

Depois que `config-<platform>.gnu` já existe, `build.mak` pode responder *"Nothing to be done"* devido a pré-requisitos order-only. Para recompilar apenas os arquivos C alterados em segundos, use `Makefile.gnu` diretamente com `CONFIG_FILE`:

```bash
cd /home/doug/threadEU/source
export PATH="$HOME/.local/bin:$PATH"

# Linux x64 incremental
for t in library interpreter backend translator; do
  make -f Makefile.gnu CONFIG_FILE=config-linux-x64.gnu -j$(nproc) "$t"
done

# Windows x64 incremental (usando euc Linux já compilado)
for t in library backend interpreter translator; do
  make -f Makefile.gnu CONFIG_FILE=config-windows-x64.gnu TRANSLATE="$PWD/build-linux-x64/euc" -j$(nproc) "$t"
done

# Windows x86 runtime incremental
make -f Makefile.gnu CONFIG_FILE=config-windows-x86.gnu TRANSLATE="$PWD/build-linux-x64/euc" -j$(nproc) library
```

---

## 3. Verificação e Testes

### Linux x64
```bash
cd /home/doug/threadEU/tests
../source/build-linux-x64/eutest \
  -eui ../source/build-linux-x64/eui \
  -euc ../source/build-linux-x64/euc \
  -cc gcc \
  -lib ../source/build-linux-x64/eu.a \
  -i ../include t_tasks.e t_regex.e
```

### Windows x64 (via interoperabilidade do WSL2)
> **REGRA CRÍTICA (`-batch`):** Sempre passe a flag **`-batch`** ao executar binários Windows do Euphoria (`eui.exe`, `euc.exe`, etc.) via terminal/automação (e redirecione `</dev/null`). Sem `-batch`, o executável Windows exibe o prompt interativo *"press any key and window will close ..."* e trava a execução automatizada.
>
> **Caminhos em WSL2:** Não passe caminhos absolutos Linux começando com `/` como argumentos de arquivo para `eui.exe` — no Windows, `/` é interpretado como opção de linha de comando. Use caminhos relativos (ex.: `cd /home/doug/threadEU/tests && ../source/build-windows-x64/eui.exe -batch -i ../include t_tasks.e -log </dev/null`).

---

## 4. Status Atual dos Builds Baseline

| Alvo | Status | Verificação Realizada |
| :--- | :--- | :--- |
| Bootstrap `eui` 4.1.0 | **OK** | `~/.local/opt/euphoria-4.1.0-Linux-x64` verificado |
| Linux `linux-x64` | **OK** | `eu.a`, `eudbg.a`, `euso.a`, `eusodbg.a`, `eub`, `eui`, `euc`, `tools`; `eutest` em `t_tasks.e` e `t_regex.e` (interpretado + traduzido): **4/4 (100%)** |
| Windows `windows-x64` | **OK** | `eu.a`, `eub.exe`, `eubw.exe`, `eui.exe`, `euiw.exe`, `euc.exe`, `tools`; executado no Windows via WSL2 (`-batch`): `t_tasks.e` (**2/2**), `t_regex.e` (**116/116**) e cross-tradução `.ex` → `.exe` executada (`platform=2`) |
| Windows `windows-x86` | **OK** | Runtime `eu.a` (32-bit) cross-compilado com sucesso via `i686-w64-mingw32-gcc` (GCC 14) |

---

## 5. Matriz Multi-Arquitetura Planejada para Release Oficial (Fase 5)

O `source/build.mak` (linha 58) e o `.github/workflows/euphoria.yml` já declaram exatamente os 6 alvos de release planejados:

| Alvo (`PLATFORM`) | Arquitetura | Cross-Compiler Debian (`apt`) | Status Atual |
| :--- | :--- | :--- | :--- |
| `linux-x64` | Linux x86_64 | `gcc` (nativo) | **Verificado (Fase 3B)** |
| `linux-x86` | Linux i686 (32-bit) | `{binutils,gcc}-i686-linux-gnu` | Planejado (Fase 5B) |
| `linux-arm` | Linux ARMv7 (`armhf`) | `{binutils,gcc}-arm-linux-gnueabihf` | Planejado (Fase 5B) |
| `linux-arm64` | Linux ARMv8 (`aarch64`) | `{binutils,gcc}-aarch64-linux-gnu` | Planejado (Fase 5B) |
| `windows-x64` | Windows x86_64 | `{binutils,gcc}-mingw-w64-x86-64` | **Verificado (Fase 3B)** |
| `windows-x86` | Windows i686 (32-bit) | `{binutils,gcc}-mingw-w64-i686` | Runtime `eu.a` verificado; pacote completo na Fase 5B |

---

## 3. Geração da Documentação (HTML, PDF, JSON, `llms.txt`)

O antigo pipeline `eudoc`/`creole`/`pdflatex` foi substituído pelo gerador próprio `tools/build_docs.py` (Python 3 stdlib, zero dependências externas):

```bash
# Gerar HTML de 3 colunas + PDF + docs-index.json + llms.txt + sitemap.xml
make docs

# Validar sintaxe Markdown/zero Creole, links internos e exemplos executáveis
make docs-check

# Verificar que alterações em include/ tocaram apenas comentários
python3 tools/verify_code_unchanged.py --base <commit>
```

A saída fica em `source/build-linux-x64/html/` (funciona tanto em `https://docs.euphoriamt.org` quanto offline via `file://`).
