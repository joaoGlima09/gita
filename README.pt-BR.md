# gita

<img src="docs/logo.png" alt="Logo do gita" width="320">

[![CI](https://github.com/joaoGlima09/gita/actions/workflows/ci.yml/badge.svg)](https://github.com/joaoGlima09/gita/actions/workflows/ci.yml) [![npm](https://img.shields.io/npm/v/git-manager-accounts)](https://www.npmjs.com/package/git-manager-accounts)

[English](README.md) · **Português**

Troque de conta do GitHub na mesma máquina com um comando e **nunca faça commit ou push com a conta errada**, mesmo quando quem roda o comando é um agente de IA (Claude Code, Codex).

```bash
gita switch trabalho
```

Em vez de deslogar e logar de novo, o `gita` mantém coerentes as quatro coisas que formam "a conta atual": o **autor do commit** (`user.name` / `user.email`), a **credencial HTTPS** usada pelo `git push`, a **chave SSH** e a conta ativa do **`gh`**. Quando algo não bate, ele falha com uma mensagem clara, em vez de usar outra conta em silêncio.

> **Status:** versão 0.4.0, com as quatro fases do [SPEC.md](SPEC.md) prontas: contas HTTPS e SSH, agentes de IA, diagnóstico, releases e autocompletar. O CI roda todos os testes no Ubuntu e no macOS com o Bash 3.2 do sistema. Disponível por `curl` e pelo [npm](https://www.npmjs.com/package/git-manager-accounts).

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
- [Licença](#licença)

## O que ele faz

| Camada | Quem controla | Se ficar errada | `gita` |
|---|---|---|---|
| Autor do commit | `user.name` / `user.email` | O commit aparece em nome da outra conta, sem erro | ✓ |
| Push/pull HTTPS | credential helper do git | Erro 403 ou "repository not found" | ✓ |
| `gh` (PRs, issues) | conta ativa do `gh` | PR aberto pela conta errada | ✓ (troca global) |
| Push/pull SSH | chave usada pelo `ssh` | Erro 403 ou "repository not found" | ✓ |

O `gh auth switch` já existe, mas só cobre a credencial e o `gh`, e só de forma global. O `gita` acrescenta o autor do commit e a chave SSH, e permite **fixar uma conta em um único repositório**.

O `gita` **não guarda tokens**. Ele pede ao `gh` o token da conta certa na hora do push (`gh auth token --user LOGIN`), então as contas continuam onde já estão: no `gh`, no keyring do sistema.

## Começo rápido

Requisitos: **git 2.31+** e **GitHub CLI (`gh`) 2.40+**, com todas as contas já logadas:

```bash
gh auth login --hostname github.com --git-protocol https --web   # uma vez por conta
gh auth status
```

Instale:

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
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
[core]
	sshCommand = '/home/voce/.config/git-manager-accounts/bin/gita' __ssh
[ssh]
	variant = ssh
[include]
	path = accounts/pessoal.gitconfig
```

- O `helper =` vazio descarta os helpers anteriores (inclusive o do `gh auth setup-git`), então o git pede a senha daquele host só ao `gita`. Outros hosts, como o `gitlab.com`, continuam com os helpers deles.
- O `include.path` aponta para a conta global. O `gita switch NOME` troca essa linha.
- O `core.sshCommand` faz o SSH passar pelo `gita`: para um host que pertence a uma conta, ele roda `ssh -i CHAVE -o IdentitiesOnly=yes` com a chave da conta ativa. Qualquer outro host (seus servidores, o `gitlab.com`) vai para o `ssh` comum, sem mudança.
- O `gita switch NOME --local` grava `gita.account`, `user.name` e `user.email` no `.git/config` do repositório. A local vence a global.
- No `git push`, o git chama `gita __credential get`. O `gita` resolve a conta (`GITA_ACCOUNT` → local → global), pede ao `gh` o token dela e responde. Sem conta, com host diferente ou sem token, explica o motivo no stderr e manda o git parar (`quit=1`), nunca caindo para outra conta.
- O git chama uma **cópia fixa** do `gita` (`~/.config/git-manager-accounts/bin/gita`). Assim o push continua funcionando se a cópia instalada mudar de lugar (por exemplo, ao trocar a versão do Node com `nvm`).

Nada é exportado no seu shell: todo o estado fica em arquivos de configuração do git. Funciona igual no bash, zsh, fish, numa IDE ou num agente que abre um shell novo a cada comando.

## Instalação

### curl (recomendado)

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

- Baixa o `gita`, o autocompletar e o `SHA256SUMS` da [última release](https://github.com/joaoGlima09/gita/releases/latest), confere todos os hashes e instala em `~/.local/bin`, sem sudo. Se um hash não bater, nada é instalado.
- `GITA_VERSION=v0.4.1` fixa uma versão. `GITA_INSTALL_DIR` muda a pasta. `GITA_NO_COMPLETIONS=1` pula o autocompletar.
- O script só executa depois de baixado por inteiro e nunca faz perguntas.
- Se `~/.local/bin` não estiver no `PATH`, ele mostra a linha a adicionar.

### npm

```bash
npm install -g git-manager-accounts
```

O pacote só distribui o script em Bash e o autocompletar: sem dependências e sem `postinstall`. O comando continua sendo `gita`, e o git sempre chama uma cópia fixa, então trocar a versão do Node com `nvm` não quebra o push.

### Pelo clone

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita && ./install.sh
```

### Autocompletar

O `install.sh` instala para bash (`~/.local/share/bash-completion/completions/gita`), fish (`~/.config/fish/completions/gita.fish`) e zsh (`~/.local/share/zsh/site-functions/_gita`). Ele completa comandos, flags e **os nomes das suas contas**. No zsh, acrescente ao `~/.zshrc`, antes do `compinit`:

```zsh
fpath=(~/.local/share/zsh/site-functions $fpath)
```

> **Conflito de nome:** existe outra ferramenta chamada `gita` (ela usa `~/.config/gita/`). Esta guarda os arquivos em `~/.config/git-manager-accounts/`, e o instalador avisa se houver outro `gita` no `PATH`.

## Uso

| Quero | Comando |
|---|---|
| Trocar a conta da máquina | `gita switch trabalho` |
| Fixar a conta neste repositório | `gita switch trabalho --local` |
| Desafixar | `gita switch --local --clear` |
| Ver a conta em uso | `gita status` |
| Listar as contas | `gita list` |
| Usar uma conta em um só comando | `gita exec trabalho -- git push` |
| Cadastrar a chave SSH de uma conta | `gita add trabalho --ssh-key ~/.ssh/id_trabalho` |
| Conferir tudo (com rede) | `gita doctor` |
| Tirar uma conta do `gita` | `gita remove trabalho` |
| Tirar o `gita` da configuração do git | `gita uninstall` |
| Cadastrar ou atualizar uma conta | `gita add NOME --login L --name N --email E` |

### `gita add NOME`

```
gita add NOME [--login L] [--email E] [--name N] [--host H] [--ssh-key CAMINHO] [--signing-key K]
```

- Em terminal interativo, pergunta o que faltar e lista as contas logadas no `gh`. Sem terminal, sai com 2 e diz qual flag falta.
- Se o login não estiver no `gh`, manda rodar `gh auth login`. O `gita` nunca pede senha nem token.
- Sem `--email`, sugere o endereço privado do GitHub (`ID+LOGIN@users.noreply.github.com`).
- `--ssh-key` recebe a chave **privada** (`~/.ssh/id_trabalho`, não a `.pub`). Só é necessária para remotes SSH (`git@github.com:...`).
- `--host` serve para GitHub Enterprise Server. `--signing-key` liga a assinatura de commits para aquela conta.
- Numa conta já cadastrada, só muda o que você informar: `gita add trabalho --ssh-key ~/.ssh/id_trabalho` mantém login, nome e e-mail. `--ssh-key ''` remove a chave.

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

Não acessa a rede. Sai com 0 quando tudo bate e com 6 quando encontra divergência, mostrando o comando que corrige cada uma. `gita status --json` e `gita list --json` imprimem uma linha de JSON no stdout:

```json
{"schema":1,"account":"trabalho","login":"joao-empresa","host":"github.com","scope":"local","origin":".git/config","name":"João Pedro","email":"joao@empresa.com","gh":"joao-empresa","ok":true,"problems":[]}
```

### `gita exec NOME -- COMANDO`

```
gita exec NOME [--with-token] -- COMANDO [ARGS...]
```

Roda um único comando com a conta, **sem gravar nada em disco**:

```bash
gita exec trabalho -- git commit -m "fix: corrige login"
gita exec trabalho -- git push
gita exec trabalho -- gh pr create --fill
```

- Define o autor, o credential helper e o `gita.account` via `GIT_CONFIG_COUNT`, que vence todos os arquivos de configuração, inclusive um `credential.helper` local e um `.git/config` somente leitura. Um `GIT_CONFIG_COUNT` existente é preservado.
- Remove `GIT_AUTHOR_*`, `GIT_COMMITTER_*`, `GH_TOKEN` e `GITHUB_TOKEN` do ambiente.
- Define o `GH_TOKEN` **somente** quando o comando é `gh` ou com `--with-token`, para o token não vazar para qualquer script.
- Termina com `exec`: argumentos, stdin, stdout e código de saída são preservados. Se o próprio `gita` falhar antes de rodar o comando, sai com 125.
- Também define o `core.sshCommand`, então remotes SSH usam a chave daquela conta.

### `gita doctor [NOME]`

Diagnóstico completo, com rede, da conta ativa (ou de `NOME`). Um ✓ ou ✗ por item, com a correção de cada ✗:

```
✓ git 2.43.0
✓ gh 2.45.0
✓ ~/.gitconfig inclui ~/.config/git-manager-accounts/main.gitconfig
✓ conta: trabalho (joao-empresa @ github.com), escopo local (.git/config)
✓ git credential devolve joao-empresa para https://github.com
✓ token válido: gh api user responde joao-empresa
✗ a chave SSH autentica como joao-pessoal, não joao-empresa
    correção: adicione ~/.ssh/id_trabalho.pub em https://github.com/settings/keys logado como joao-empresa
```

Confere as versões do git e do `gh`, o include e a cópia fixa, variáveis de ambiente que vencem a configuração, **qual helper o git usa de verdade** (um `credential.helper` no `.git/config` pode passar na frente do `gita`), se o token responde com o login esperado, a chave SSH com `ssh -T` (comparando o login de "Hi LOGIN!"), remotes com alias de SSH (`git@github-work:...`, que o `gita` não controla) e outros programas `gita` no `PATH`. Sai com 0 quando tudo é ✓ e com 6 caso contrário.

### `gita remove NOME` e `gita uninstall`

- O `remove` apaga só o cadastro da conta no `gita` (ela continua logada no `gh`) e recusa a conta global em uso.
- O `uninstall` remove o include do `~/.gitconfig` e os arquivos do `gita`, mantendo os backups. Repositórios fixados com `--local` mantêm o `user.*` local.
- Os dois pedem confirmação; sem terminal, exigem `--yes`.

## Uso com agentes de IA

O `gita` foi pensado para ser chamado por agentes: nenhum comando espera entrada quando o stdin não é terminal, dados vão para o stdout e avisos para o stderr, e todo erro termina com o comando que resolve.

Rode `gita help agents` e cole o resultado no `AGENTS.md` ou `CLAUDE.md` do projeto:

```markdown
## Contas do GitHub
Esta máquina tem mais de uma conta, gerenciadas pelo `gita`.
- Antes do primeiro commit, rode `gita status --json` e confira `account` e `email`.
- Se eu pedir uma conta específica, use `gita exec CONTA -- git commit ...` e o mesmo para `git push` e `gh`.
- Não rode `git config user.*` nem `gh auth switch`.
- `gita switch CONTA` muda a máquina toda: só rode se eu pedir para trocar de conta. Para fixar um repositório, use `gita switch CONTA --local`.
- Se o `gita` falhar, pare e me avise. Não tente outra conta.
```

Depois é só pedir: *"faça o commit com a conta trabalho"*. O agente roda `gita exec trabalho -- git commit -m "..."`, que usa a conta só naquele comando, sem trocar a sua.

**Sandboxes:**

- **Claude Code** com o sandbox ligado: a escrita no `.git/config` pode falhar e o `~/.ssh` fica oculto. Prefira `gita exec` com remotes HTTPS. Se o `gh auth token` não alcançar o keyring dentro do sandbox, rode o push fora dele.
- **Codex** no modo padrão `workspace-write`: o `.git` é somente leitura e a rede fica desligada. Commit e push precisam sair do sandbox com qualquer ferramenta; o `gita` não contorna isso.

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
| 125 | O `gita exec` falhou antes de rodar o comando (nos demais casos, devolve o código do comando) |

## Limitações

- Aliases de SSH do `~/.ssh/config` (`git@github-work:...`) não são controlados pelo `gita`: use `git@github.com:...` e deixe o `gita` escolher a chave. O `gita doctor` avisa quando encontra um.
- Com várias chaves no `ssh-agent`, uma chave listada para o host no `~/.ssh/config` ainda pode ser oferecida. Ainda não foi verificado com chaves reais.
- Só GitHub e GitHub Enterprise Server (sem GitLab ou Bitbucket).
- Não reescreve o autor de commits antigos. Para o último commit, ainda sem push: `git commit --amend --reset-author --no-edit`.
- O git descarta `GIT_CONFIG_COUNT` ao entrar em submódulos. Para commitar em um com `exec`, rode o `gita exec` dentro dele.

## Se algo der errado

- **"Repository not found" ou erro 403 no push:** quase sempre é a conta errada. Rode `gita status`.
- **Troquei, mas o projeto continua na outra conta:** ele está fixado. Rode `gita switch NOME --local` ou `gita switch --local --clear`.
- **O commit saiu com o autor errado:** troque a conta e rode `git commit --amend --reset-author --no-edit` (corrige só o último commit).
- **O push pede usuário e senha:** veja se o remote é HTTPS (`git remote -v`) e se a conta está logada (`gh auth status`).
- **Outro problema:** rode `gita doctor`. Ele mostra a correção de cada item.
- **Desfazer tudo:** `gita uninstall`. O `~/.gitconfig` original fica guardado em `~/.config/git-manager-accounts/backup/`.

## Desenvolvimento

### A partir do código

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita
```

Os testes usam [bats-core](https://github.com/bats-core/bats-core) e [ShellCheck](https://www.shellcheck.net/):

```bash
shellcheck bin/gita install.sh scripts/dist.sh tests/helpers/bin/gh tests/helpers/bin/ssh
shellcheck -s bash tests/helpers/common.bash completions/gita.bash
bats tests/
```

Cada teste roda com um `HOME` temporário (com espaço e acento no caminho), um `GH_CONFIG_DIR` próprio e `gh` e `ssh` falsos. **Nenhum teste toca a sua configuração real nem a rede.**

### Estrutura do projeto

```
bin/gita                executável único (compatível com Bash 3.2)
completions/            autocompletar para bash, zsh e fish
install.sh              instalador usado pelo curl
scripts/dist.sh         monta os arquivos da release e o SHA256SUMS
package.json            pacote npm (só distribuição)
.github/workflows/      CI (Ubuntu e macOS) e release
tests/*.bats            testes
AGENTS.md               instruções para agentes de IA que trabalham neste repositório
tests/helpers/          gh e ssh falsos, setup comum
SPEC.md                 especificação e fases
TUTORIAL.md             primeiro uso no Ubuntu
```

### Publicando uma versão

1. Atualize o `GITA_VERSION` no `bin/gita` e o `version` no `package.json` (um teste confere se batem).
2. Faça o commit, crie a tag e dê push: `git tag v0.5.0 && git push origin v0.5.0`.
3. O workflow de release roda os testes, monta os arquivos com `scripts/dist.sh` e publica a release no GitHub com o `SHA256SUMS`. O instalador por `curl` passa a usá-la na hora.
4. npm: `npm publish` a partir de um clone limpo da tag, com `--otp=CÓDIGO` do app do 2FA. Se a conta usa publicação em etapas, aprove a versão no npmjs.com depois.

### Contribuindo

Leia o [SPEC.md](SPEC.md) antes: ele tem as decisões de arquitetura e os cenários que cada fase precisa passar. Os commits seguem o [Conventional Commits](https://www.conventionalcommits.org/pt-br/). Mantenha o `bin/gita` em arquivo único e compatível com Bash 3.2 (sem arrays associativos, `mapfile` ou `${x,,}`), e rode `shellcheck` e `bats` antes de abrir um PR.

## Roadmap

- [x] **Fase 1:** contas HTTPS: `setup`, `add`, `list`, `switch` (global e por repositório), `status`, credential helper, `install.sh`
- [x] **Fase 2:** agentes: `gita exec`, `--json`, `gita help agents`
- [x] **Fase 3:** SSH e diagnóstico: chave SSH por conta, `doctor`, `remove`, `uninstall`
- [x] **Fase 4:** distribuição: releases no GitHub com `SHA256SUMS`, autocompletar, CI em Ubuntu e macOS
- [x] Pacote npm: [`git-manager-accounts`](https://www.npmjs.com/package/git-manager-accounts)
- [ ] Depois: regra por pasta (`includeIf`), `gita clone CONTA URL`, hook `pre-push`, Homebrew e `.deb`

## Licença

[MIT](LICENSE) © joaoGlima09
