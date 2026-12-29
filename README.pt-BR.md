# gita

[English](README.md) · **Português**

Troque de conta do GitHub na mesma máquina com um comando e **nunca faça commit ou push com a conta errada**, mesmo quando quem roda o comando é um agente de IA (Claude Code, Codex).

```bash
gita switch trabalho
```

Em vez de deslogar e logar de novo, o `gita` mantém coerentes as quatro coisas que formam "a conta atual": o **autor do commit** (`user.name` / `user.email`), a **credencial HTTPS** usada pelo `git push`, a **chave SSH** e a conta ativa do **`gh`**. Quando algo não bate, ele falha com uma mensagem clara, em vez de usar outra conta em silêncio.

> **Status:** versão 0.1.0 (fase 1 do [SPEC.md](SPEC.md)). Contas HTTPS funcionam: `setup`, `add`, `list`, `switch` e `status`. O `exec` para agentes de IA, as contas SSH e o `doctor` vêm em seguida. Testado no Ubuntu com git 2.43 e `gh` 2.45.

## Sumário

- [O que ele faz](#o-que-ele-faz)
- [Começo rápido](#começo-rápido)
- [Como funciona](#como-funciona)
- [Instalação](#instalação)
- [Uso](#uso)
- [Uso com agentes de IA](#uso-com-agentes-de-ia)
- [Arquivos](#arquivos)
- [Códigos de saída](#códigos-de-saída)
- [Limitações](#limitações)
- [Se algo der errado](#se-algo-der-errado)
- [Desenvolvimento](#desenvolvimento)
- [Roadmap](#roadmap)

## O que ele faz

| Camada | Quem controla | Se ficar errada | `gita` |
|---|---|---|---|
| Autor do commit | `user.name` / `user.email` | O commit aparece em nome da outra conta, sem erro | ✓ |
| Push/pull HTTPS | credential helper do git | Erro 403 ou "repository not found" | ✓ |
| `gh` (PRs, issues) | conta ativa do `gh` | PR aberto pela conta errada | ✓ (troca global) |
| Push/pull SSH | chave usada pelo `ssh` | Erro 403 ou "repository not found" | fase 3 |

O `gh auth switch` já existe, mas só cobre a credencial e o `gh`, e só de forma global. O `gita` acrescenta o autor do commit e permite **fixar uma conta em um único repositório**.

O `gita` **não guarda tokens**. Ele pede ao `gh` o token da conta certa na hora do push (`gh auth token --user LOGIN`), então as contas continuam onde já estão: no `gh`, no keyring do sistema.

## Começo rápido

Requisitos: **git 2.31+** e **GitHub CLI (`gh`) 2.40+**, com todas as contas já logadas:

```bash
gh auth login --hostname github.com --git-protocol https --web   # uma vez por conta
gh auth status
```

Instale a partir do clone (a instalação por `curl` em uma linha funciona depois da primeira release):

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita && ./install.sh
```

Cadastre as contas. A primeira vira a conta global:

```bash
gita add pessoal  --login joao-pessoal --name "João Pedro" --email joao@gmail.com
gita add trabalho --login joao-empresa --name "João Pedro" --email joao@empresa.com
```

Depois:

```bash
gita switch trabalho           # a máquina toda passa a usar trabalho
gita status                    # mostra a conta e o e-mail em uso
gita switch pessoal --local    # fixa este repositório na pessoal
```

O passo a passo completo para o primeiro uso no Ubuntu está no [TUTORIAL.md](TUTORIAL.md).

## Como funciona

O `gita setup` (rodado automaticamente pelo primeiro `gita add`) acrescenta **uma linha** no fim do seu `~/.gitconfig`: um `include` de um arquivo gerenciado pelo `gita`:

```ini
# ~/.config/git-manager-accounts/main.gitconfig (gerado)
[credential "https://github.com"]
	helper =
	helper = !'/home/voce/.config/git-manager-accounts/bin/gita' __credential
[include]
	path = accounts/pessoal.gitconfig
```

- O `helper =` vazio descarta os helpers anteriores (inclusive o do `gh auth setup-git`), então o git pede a senha daquele host só ao `gita`. Outros hosts, como o `gitlab.com`, continuam com os helpers deles.
- O `include.path` aponta para a conta global. O `gita switch NOME` troca essa linha.
- O `gita switch NOME --local` grava `gita.account`, `user.name` e `user.email` no `.git/config` do repositório. A local vence a global.
- No `git push`, o git chama `gita __credential get`. O `gita` resolve a conta (`GITA_ACCOUNT` → local → global), pede ao `gh` o token dela e responde. Sem conta, com host diferente ou sem token, explica o motivo no stderr e manda o git parar (`quit=1`), nunca caindo para outra conta.
- O git chama uma **cópia fixa** do `gita` (`~/.config/git-manager-accounts/bin/gita`). Assim o push continua funcionando se a cópia instalada mudar de lugar (por exemplo, ao trocar a versão do Node com `nvm`).

Nada é exportado no seu shell: todo o estado fica em arquivos de configuração do git. Funciona igual no bash, zsh, fish, numa IDE ou num agente que abre um shell novo a cada comando.

## Instalação

### Pelo clone (hoje)

```bash
./install.sh
```

Copia o `bin/gita` para `~/.local/bin`, sem sudo. Se `~/.local/bin` não estiver no `PATH`, o instalador mostra a linha a adicionar.

### curl (depois da primeira release)

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

Baixa o `gita` e o `SHA256SUMS` da última release, confere o hash e instala em `~/.local/bin`. `GITA_VERSION=v0.1.0` fixa uma versão. O script só executa depois de baixado por inteiro.

### npm (depois da primeira release)

```bash
npm install -g git-manager-accounts
```

O pacote só distribui o script em Bash: sem dependências e sem `postinstall`. O comando continua sendo `gita`.

> **Conflito de nome:** existe outra ferramenta chamada `gita` (ela usa `~/.config/gita/`). Esta guarda os arquivos em `~/.config/git-manager-accounts/`, e o instalador avisa se houver outro `gita` no `PATH`.

## Uso

| Quero | Comando |
|---|---|
| Trocar a conta da máquina | `gita switch trabalho` |
| Fixar a conta neste repositório | `gita switch trabalho --local` |
| Desafixar | `gita switch --local --clear` |
| Ver a conta em uso | `gita status` |
| Listar as contas | `gita list` |
| Cadastrar ou atualizar uma conta | `gita add NOME --login L --name N --email E` |

### `gita add NOME`

```
gita add NOME [--login L] [--email E] [--name N] [--host H] [--signing-key K]
```

- Em terminal interativo, pergunta o que faltar e lista as contas logadas no `gh`. Sem terminal, sai com 2 e diz qual flag falta.
- Se o login não estiver no `gh`, manda rodar `gh auth login`. O `gita` nunca pede senha nem token.
- Sem `--email`, sugere o endereço privado do GitHub (`ID+LOGIN@users.noreply.github.com`).
- `--host` serve para GitHub Enterprise Server. `--signing-key` liga a assinatura de commits para aquela conta.

### `gita switch NOME`

- Sem flag (ou com `--global`): troca a máquina toda e a conta ativa do `gh`, de dentro ou de fora de um repositório.
- `--local`: fixa a conta só no repositório atual.
- Sempre diz o escopo:

```
✓ trabalho (joao-empresa, joao@empresa.com) agora é a conta global
✓ trabalho (joao-empresa, joao@empresa.com) fixada em ~/dev/api
```

- Uma troca global dentro de um repositório fixado em outra conta é aplicada, mas o `gita` avisa que **ali a conta não mudou** e sai com 6.
- Depois de gravar, o `gita` relê a configuração efetiva. Se outra coisa estiver vencendo (um `user.email` acrescentado ao `~/.gitconfig` depois do include, uma variável `GIT_AUTHOR_EMAIL`), ele diz qual arquivo ou variável é e sai com 6.

### `gita status`

```
conta:   trabalho (joao-empresa @ github.com)
escopo:  local  (.git/config)
autor:   João Pedro <joao@empresa.com>
gh:      joao-pessoal
✓ tudo coerente
```

Não acessa a rede. Sai com 0 quando tudo bate e com 6 quando encontra divergência, mostrando o comando que corrige cada uma.

## Uso com agentes de IA

O `gita` foi pensado para ser chamado por agentes: nenhum comando espera entrada quando o stdin não é terminal, dados vão para o stdout e avisos para o stderr, e todo erro termina com o comando que resolve.

Na fase 2: `gita exec CONTA -- git push` (usa uma conta em um único comando, sem gravar nada, o que funciona dentro de sandboxes que bloqueiam o `.git/config`), saída `--json` e `gita help agents`, um bloco para colar no seu `AGENTS.md` ou `CLAUDE.md`.

## Arquivos

```
~/.config/git-manager-accounts/     (modo 700)
├── main.gitconfig              incluído pelo ~/.gitconfig
├── bin/gita                    cópia fixa chamada pelo git
├── accounts/
│   ├── pessoal.gitconfig
│   └── trabalho.gitconfig
└── backup/                     cópia do ~/.gitconfig antes do setup
```

Todos são arquivos comuns de configuração do git. Nenhum token é gravado em lugar nenhum.

## Códigos de saída

| Código | Significado |
|---|---|
| 0 | Sucesso |
| 1 | Erro inesperado |
| 2 | Uso incorreto |
| 3 | Conta inexistente |
| 4 | Sem credencial, ou dependência ausente/antiga |
| 5 | Fora de um repositório |
| 6 | Configuração divergente |
| 7 | Sem permissão de escrita |

## Limitações

- Por enquanto, só remotes HTTPS. Com remote SSH, o `switch` avisa e mostra o `git remote set-url` para passar a HTTPS.
- Só GitHub e GitHub Enterprise Server (sem GitLab ou Bitbucket).
- Não reescreve o autor de commits antigos. Para o último commit, ainda sem push: `git commit --amend --reset-author --no-edit`.
- O git descarta `GIT_CONFIG_COUNT` ao entrar em submódulos (relevante para o `exec`, fase 2).

## Se algo der errado

- **"Repository not found" ou erro 403 no push:** quase sempre é a conta errada. Rode `gita status`.
- **Troquei, mas o projeto continua na outra conta:** ele está fixado. Rode `gita switch NOME --local` ou `gita switch --local --clear`.
- **O commit saiu com o autor errado:** troque a conta e rode `git commit --amend --reset-author --no-edit` (corrige só o último commit).
- **O push pede usuário e senha:** veja se o remote é HTTPS (`git remote -v`) e se a conta está logada (`gh auth status`).
- **Desfazer tudo:** apague a linha de `include` do fim do `~/.gitconfig` (o original está em `~/.config/git-manager-accounts/backup/`). O `gita uninstall` vem na fase 3.

## Desenvolvimento

### A partir do código

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita
```

Os testes usam [bats-core](https://github.com/bats-core/bats-core) e [ShellCheck](https://www.shellcheck.net/):

```bash
shellcheck bin/gita install.sh tests/helpers/bin/gh
bats tests/
```

Cada teste roda com um `HOME` temporário (com espaço e acento no caminho), um `GH_CONFIG_DIR` próprio e um `gh` falso. **Nenhum teste toca a sua configuração real nem a rede.**

### Estrutura do projeto

```
bin/gita                executável único (compatível com Bash 3.2)
install.sh              instalador usado pelo curl
package.json            pacote npm (só distribuição)
tests/*.bats            testes
tests/helpers/          gh falso e setup comum
SPEC.md                 especificação e fases
TUTORIAL.md             primeiro uso no Ubuntu
```

### Contribuindo

Leia o [SPEC.md](SPEC.md) antes: ele tem as decisões de arquitetura e os cenários que cada fase precisa passar. Mantenha o `bin/gita` em arquivo único e compatível com Bash 3.2 (sem arrays associativos, `mapfile` ou `${x,,}`), e rode `shellcheck` e `bats` antes de abrir um PR.

## Roadmap

- [x] **Fase 1:** contas HTTPS: `setup`, `add`, `list`, `switch` (global e por repositório), `status`, credential helper, `install.sh`
- [ ] **Fase 2:** agentes: `gita exec`, `--json`, `gita help agents`
- [ ] **Fase 3:** SSH e diagnóstico: chave SSH por conta, `doctor`, `remove`, `uninstall`
- [ ] **Fase 4:** distribuição: releases no GitHub com `SHA256SUMS`, pacote npm, autocompletar, CI em Ubuntu e macOS
- [ ] Depois: regra por pasta (`includeIf`), `gita clone CONTA URL`, hook `pre-push`, Homebrew e `.deb`
