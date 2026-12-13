# Guia de Compilação (Linux Nativo & Windows Cross-Compile)

## Ambiente Base

- **Sistema Operacional:** Debian GNU/Linux 13 (`trixie`) sobre WSL2 (`x86_64`)
- **Repositório local:** `/home/doug/threadEU`
- **Branch base:** `master` (commit upstream inicial: `fdac8fd9`)

---

## 1. Ferramentas e Dependências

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

### 1.2 Pacotes do Sistema (Debian 13 / apt)

Para compilar nativamente em Linux (`x86_64`) e realizar cross-compile para Windows (`x64` e `x86`), instale os pacotes abaixo:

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

> **Nota:** `build-essential` fornece `gcc`, `g++`, `make`, `libc6-dev` e `binutils` para Linux x64. Os pacotes `*-mingw-w64-*` fornecem `x86_64-w64-mingw32-gcc`, `i686-w64-mingw32-gcc` e `windres` para cross-compile Windows.

---

## 2. Comandos de Compilação

O OpenEuphoria fornece dois fluxos oficiais na pasta `source/`:

### Fluxo A — `build.mak` (Recomendado, idêntico ao CI oficial)

```bash
cd /home/doug/threadEU/source
export PATH="$HOME/.local/bin:$PATH"

# Linux x64 (gera eubin nativo, bibliotecas, interpretador, tradutor e ferramentas)
make -f build.mak -j$(nproc) PLATFORM=linux-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools

# Windows x64 (cross-compile via x86_64-w64-mingw32-gcc)
make -f build.mak -j$(nproc) PLATFORM=windows-x64 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools

# Windows x86 (cross-compile via i686-w64-mingw32-gcc)
make -f build.mak -j$(nproc) PLATFORM=windows-x86 USE_CCACHE=1 WITH_EUBIN=1 WITH_EUDOC=0 WITH_CREOLE=0 library backend interpreter translator tools
```

### Fluxo B — `./configure` + `make` (Desenvolvimento rápido em diretório dedicado)

```bash
cd /home/doug/threadEU/source
export PATH="$HOME/.local/bin:$PATH"

# Linux x64
./configure --arch x86_64 --plat LINUX --build ./build-linux-x64 --eubin "$HOME/.local/opt/euphoria-4.1.0-Linux-x64/bin"
make -j$(nproc)

# Windows x64
./configure --arch x86_64 --plat WINDOWS --cc-prefix x86_64-w64-mingw32- --build ./build-windows-x64 --eubin "$HOME/.local/opt/euphoria-4.1.0-Linux-x64/bin"
make -j$(nproc)
```

---

## 3. Verificação e Testes

- **Linux:** executar `./build-linux-x64/eui -v`, rodar scripts de smoke test e a suíte `eutest` em `tests/`.
- **Windows:** validar artefatos gerados (`file build-windows-x64/eui.exe`, `euc.exe`, `eub.exe`, `eu.a`) e, sob WSL2, é possível inclusive executar `build-windows-x64/eui.exe -v` diretamente via interoperabilidade do WSL2 com Windows!

---

## 4. Status Atual dos Builds Baseline

| Alvo | Status | Observações |
| :--- | :--- | :--- |
| Bootstrap `eui` 4.1.0 | **OK** | Instalado em `~/.local/opt/euphoria-4.1.0-Linux-x64` e verificado |
| Linux `x86_64` | **Pendente** | Aguardando instalação dos pacotes `apt` (`build-essential`, `ccache`) |
| Windows `x86_64` | **Pendente** | Aguardando instalação dos pacotes `apt` (`mingw-w64`) |
| Windows `x86` | **Pendente** | Aguardando instalação dos pacotes `apt` (`mingw-w64`) |
