# gita (Git Manager Accounts): especificação

Documento de instrução para o Claude Code. Leia inteiro antes de escrever código e implemente **uma fase por vez** (seção 11), parando no fim de cada uma com os testes passando.

## 1. Problema e objetivo

O usuário tem mais de uma conta do GitHub já autenticada na mesma máquina (ex.: `trabalho` e `pessoal`) e hoje precisa deslogar e logar para alternar. O `gita` faz isso com um comando:

```bash
gita switch trabalho
```

O objetivo não é só trocar rápido. É **nunca commitar ou dar push com a conta errada**, inclusive quando quem roda o comando é um agente de IA (Claude Code, Codex).

**Fora de escopo:** criar contas ou tokens, armazenar segredos, GitLab/Bitbucket, interface gráfica, reescrever o autor de commits antigos.

## 2. O que "trocar de conta" significa

São quatro coisas independentes. O `gita` precisa manter todas coerentes:

| Camada | Quem controla | Efeito se ficar errada |
|---|---|---|
| Autor do commit | `user.name` / `user.email` | Commit aparece em nome da outra conta. O `git commit` não autentica nada, então não há erro |
| Push/pull HTTPS | Credential helper do git | Erro 403 ou "repository not found" |
| Push/pull SSH | Chave usada pelo `ssh` | Idem |
| Comando `gh` (PRs, issues) | Conta ativa do `gh` ou `GH_TOKEN` | PR aberto pela conta errada |

O `gh auth switch` já existe, mas só cobre a segunda e a quarta, de forma global. Autor do commit e troca por diretório estão declaradamente fora do escopo dele.

## 3. Decisões de arquitetura

| # | Decisão | Motivo |
|---|---|---|
| D1 | Executável no `PATH`, em **Bash compatível com 3.2**, em arquivo único. Não é função de shell nem usa `source` | Funciona igual chamado de bash, zsh, fish ou por um agente. 3.2 é a versão do macOS |
| D2 | Estado fica em **configuração do git**, nunca em variáveis exportadas no shell do usuário | Um processo filho não altera o ambiente do pai, e agentes rodam cada comando em um shell novo |
| D3 | `gita` **não guarda tokens**. Pede ao `gh` na hora: `gh auth token --hostname H --user LOGIN` | O `gh` já guarda várias contas, no keyring quando disponível |
| D4 | `switch` é **global por padrão**: muda a conta da máquina toda. `--global` faz o mesmo, de forma explícita. `--local` fixa a conta só no repositório atual | Escolha do usuário: um comando curto troca tudo. Como a troca afeta outros terminais e agentes em paralelo, agentes usam `exec` ou `--local` |
| D5 | `gita exec CONTA -- comando` usa a conta em **um único comando, sem gravar nada** | O sandbox dos agentes pode bloquear escrita em `.git/config` |
| D6 | Na dúvida, **falhar com mensagem clara**. Nunca cair em silêncio para outra conta | É o erro que a ferramenta existe para evitar |
| D7 | Diretório de configuração é `git-manager-accounts`, não `gita` | Já existe outra ferramenta `gita`, que usa `~/.config/gita/`. O comando continua sendo `gita`; pacotes publicados (Homebrew, `.deb`) usam o nome `git-manager-accounts` |
| D8 | Instalação por **`curl` em uma linha** (principal) e por **npm** (`git-manager-accounts`). O código continua em Bash; o npm só distribui | Uma linha, sem clonar nada. O `gita` é chamado pelo git a cada push, então não deve depender de Node |
| D9 | A configuração do git aponta para uma **cópia fixa** do executável, em `git-manager-accounts/bin/gita`, e não para o local de instalação | Com `nvm`, o pacote global fica na pasta de uma versão do Node. Ao trocar de versão, o caminho deixaria de existir e o push quebraria |

**Resolução da conta ativa, em ordem:** variável `GITA_ACCOUNT` → `gita.account` efetivo segundo o git (local vence global) → erro.

**Dependências:** git ≥ 2.31 (`GIT_CONFIG_COUNT`); `gh` ≥ 2.40 (várias contas) para contas HTTPS e para usar `gh`; `ssh` para contas SSH. Não exigir `jq`.

## 4. Arquivos

```
${XDG_CONFIG_HOME:-~/.config}/git-manager-accounts/     (modo 700)
├── main.gitconfig              incluído pelo ~/.gitconfig
├── bin/gita                    cópia fixa usada pelo git (D9)
├── accounts/
│   ├── trabalho.gitconfig
│   └── pessoal.gitconfig
└── backup/                     cópia do ~/.gitconfig antes do setup
```

Todos os arquivos são no formato do git. Leia e grave sempre com `git config --file`, nunca com `sed` ou `grep`.

**accounts/trabalho.gitconfig**

```ini
[gita]
	account = trabalho
	login = joao-empresa
	host = github.com
	sshKey = /home/joao/.ssh/id_trabalho
[user]
	name = João Pedro
	email = joao@empresa.com
```

`sshKey` é opcional. Se o usuário informar assinatura: `user.signingkey`, `gpg.format` e `commit.gpgsign`.

**main.gitconfig** (gerado; `/caminho/gita` é o caminho absoluto da cópia fixa, porque IDEs podem não ter o `gita` no `PATH`)

```ini
[credential "https://github.com"]
	helper =
	helper = !'/caminho/gita' __credential
[core]
	sshCommand = '/caminho/gita' __ssh
[ssh]
	variant = ssh
[include]
	path = accounts/pessoal.gitconfig
```

- O `helper =` vazio é obrigatório: descarta os helpers anteriores, inclusive o do `gh auth setup-git`.
- Gerar um bloco `credential` para cada `host` distinto entre as contas.
- `include.path` aponta para a conta global. `gita switch NOME` troca essa linha.
- No `~/.gitconfig` entra **apenas** um `include.path` para este arquivo, no fim. Nada existente é apagado.

**Troca local** (`--local`) grava em `.git/config`: `gita.account`, `user.name`, `user.email` e as chaves de assinatura, se houver. Ao trocar para uma conta sem assinatura, remover as chaves que o `gita` gravou antes.

## 5. Comandos

Nome de conta: `^[A-Za-z0-9][A-Za-z0-9._-]{0,38}$`. Validar **antes** de montar qualquer caminho.

### `gita setup`
Verifica dependências, faz backup do `~/.gitconfig`, cria os arquivos e adiciona o include. É idempotente. `setup`, `add` e `switch` atualizam a cópia fixa quando ela difere do executável em uso. Avisa se já houver `core.sshCommand` global. O primeiro `gita add` chama o setup se necessário.

### `gita add NOME [--login L] [--email E] [--name N] [--host H] [--ssh-key CAMINHO] [--signing-key K]`
- Em terminal interativo, pergunta o que faltar e lista as contas já logadas no `gh`. Sem terminal, erro 2 indicando a flag que falta.
- Se o login não estiver no `gh`, instrui a rodar `gh auth login`. Não coleta senha nem token.
- Se faltar e-mail, sugere o noreply `ID+LOGIN@users.noreply.github.com`, com o ID vindo de `gh api user`.
- A primeira conta adicionada vira a padrão.

### `gita switch NOME [--global | --local]`
- Sem flag, ou com `--global`: troca a conta da máquina toda, de dentro ou de fora de um repositório.
- `--local`: fixa a conta só no repositório atual. Fora de repositório é erro 5.
- `--global` e `--local` juntos: erro 2.
- **Repositório fixado em outra conta:** a local vence a global. Se a troca global for feita dentro de um repositório assim, ela é aplicada, mas o comando avisa em destaque que ali a conta **não mudou** e sai com 6:

```
✓ pessoal agora é a conta global
⚠ Este repositório está fixado em trabalho e continua usando essa conta.
  Para mudar aqui:  gita switch pessoal --local
  Para desafixar:   gita switch --local --clear
```

- O mesmo aviso vale para um `user.email` local gravado à mão, sem `gita.account`. Nesse caso, sugerir `gita switch NOME --local`.
- `gita switch --local --clear`: remove do `.git/config` as chaves gravadas pelo `gita`. O repositório volta a seguir a conta global.
- Conta inexistente: erro 3, listando as disponíveis. Não altera nada.
- A troca global também roda `gh auth switch --hostname H --user L`, se a conta estiver no `gh`.
- Relê a configuração efetiva depois de gravar. Se não bater, erro 6 dizendo qual arquivo ou variável está vencendo.
- Se o arquivo de destino não for gravável, erro 7 sugerindo o `gita exec` equivalente.
- **Sempre** diz o escopo:

```
✓ trabalho (joao-empresa, joao@empresa.com) agora é a conta global
✓ trabalho (joao-empresa, joao@empresa.com) fixada em ~/dev/api
```

### `gita exec NOME [--with-token] -- COMANDO [ARGS...]`
Roda o comando com a conta, sem gravar em disco:

1. Define `GITA_ACCOUNT`.
2. Acrescenta via `GIT_CONFIG_COUNT/KEY_n/VALUE_n`: `user.*`, `gita.account`, assinatura, `core.sshCommand`, `ssh.variant` e o par `credential.https://HOST.helper` (vazio + `gita __credential`). **Somar** ao `GIT_CONFIG_COUNT` existente.
3. Remove do ambiente `GIT_AUTHOR_NAME/EMAIL`, `GIT_COMMITTER_NAME/EMAIL`, `GIT_SSH_COMMAND`, `GIT_SSH`, `GH_TOKEN` e `GITHUB_TOKEN`.
4. Define `GH_TOKEN` (ou `GH_ENTERPRISE_TOKEN` para GitHub Enterprise Server) **somente** se o comando for `gh` ou houver `--with-token`. Assim o token não vaza para qualquer script.
5. Termina com `exec`, preservando argumentos, stdin/stdout e código de saída.

```bash
gita exec trabalho -- git commit -m "fix: corrige login"
gita exec trabalho -- git push
gita exec trabalho -- gh pr create --fill
```

### `gita status [--json]`
Conta ativa, escopo, origem, e-mail efetivo, conta ativa do `gh` e divergências. Não acessa a rede. Sai com 0 se coerente e 6 se houver divergência (ex.: `GIT_AUTHOR_EMAIL` definido, `user.email` editado à mão).

```json
{"schema":1,"account":"trabalho","login":"joao-empresa","host":"github.com","scope":"local","name":"João Pedro","email":"joao@empresa.com","ok":true,"problems":[]}
```

### `gita list [--json]`
Contas cadastradas, com `*` na ativa. JSON: `{"schema":1,"accounts":[{"name","login","host","email","active","default"}]}`.

### `gita doctor [NOME]`
Diagnóstico com rede, um ✓/✗ por item e a correção de cada ✗:
- Versões de git e `gh`; include presente; caminho do executável ainda válido.
- Helper efetivo do host é o `gita` (um helper no `.git/config` pode passar na frente).
- Token existe e `gh api user` retorna o login esperado.
- SSH: extrai o login de "Hi LOGIN!" em `ssh -T git@HOST` e compara. O comando sai com 1 mesmo quando dá certo.
- Remote usa alias de SSH (`git@github-work:...`): avisar que o `gita` não controla esse host.
- Outro `gita` no `PATH`.

### `gita remove NOME` / `gita uninstall`
`remove` apaga só o cadastro local (não desloga do `gh`) e recusa a conta global em uso. `uninstall` remove o include e os arquivos do `gita`, e lembra que repositórios já vinculados mantêm `user.*` local. Ambos pedem confirmação; sem terminal, exigem `--yes`.

### Internos (não aparecem no help)

**`gita __credential get|store|erase`**, protocolo do `git credential`:
- `store` e `erase`: ler stdin e sair com 0.
- `get`: resolver a conta e conferir `protocol=https` e o host. Responder `username=` e `password=`, substituindo qualquer usuário embutido na URL.
- Sem conta, host diferente ou sem token: explicar em **stderr** e responder `quit=1`, para o git não tentar outra credencial.

**`gita __ssh ARGS...`**:
- Host não pertence a nenhuma conta: `exec ssh "$@"` sem mudar nada.
- Host gerenciado, conta com `sshKey`: `exec ssh -i CHAVE -o IdentitiesOnly=yes "$@"`.
- Host gerenciado, conta sem `sshKey`: falhar, sugerindo cadastrar a chave ou usar remote HTTPS.

## 6. Códigos de saída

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
| 125 | Falha do próprio `gita exec` antes de rodar o comando. Nos demais casos, devolve o código do comando |

## 7. Uso por agentes de IA

- Nenhum comando espera entrada quando stdin não é terminal.
- Dados vão para stdout; avisos e erros, para stderr. Cores só em terminal, respeitando `NO_COLOR`.
- Mensagens de erro terminam com o comando que resolve.
- `gita help agents` imprime o bloco abaixo, para colar no `AGENTS.md` ou `CLAUDE.md` do usuário:

```markdown
## Contas do GitHub
Esta máquina tem mais de uma conta, gerenciadas pelo `gita`.
- Antes do primeiro commit, rode `gita status --json` e confira `account` e `email`.
- Se eu pedir uma conta específica, use `gita exec CONTA -- git commit ...` e o mesmo para `git push` e `gh`.
- Não rode `git config user.*` nem `gh auth switch`.
- `gita switch CONTA` muda a máquina toda: só rode se eu pedir para trocar de conta. Para fixar um repositório, use `gita switch CONTA --local`.
- Se o `gita` falhar, pare e me avise. Não tente outra conta.
```

**Sandboxes** (documentar no README):
- **Claude Code** com sandbox ligado: escrita em `.git/config` pode falhar e `~/.ssh` fica oculto. Preferir `gita exec` com HTTPS.
- **Codex** no modo padrão `workspace-write`: `.git` é somente leitura e a rede é desligada. Commit e push precisam sair do sandbox com qualquer ferramenta; o `gita` não contorna isso.

## 8. Segurança

- Token nunca em arquivo, log, mensagem de erro, argumento de processo ou saída de `--json`.
- Sem `eval`. Expansões sempre entre aspas. Comandos montados em arrays.
- Desligar `set -x` ao redor da leitura do token.
- Escapar corretamente o caminho do executável em `main.gitconfig` (pode ter espaço, acento ou aspas).
- Escrever em arquivo temporário e renomear, exceto quando o `git config` já fizer isso.
- Valores vindos do repositório (`gita.account` local) são não confiáveis: validar o nome como na seção 5.

## 9. Estrutura do projeto

```
gita/
├── bin/gita              executável único
├── completions/          bash, zsh, fish
├── install.sh            instalador chamado pelo curl
├── package.json          pacote npm
├── tests/                bats-core
│   ├── helpers/          gh e ssh falsos
│   └── *.bats
├── .github/workflows/ci.yml
├── AGENTS.md
├── CLAUDE.md             apenas "@AGENTS.md"
├── README.md
├── TUTORIAL.md           primeiro uso; precisa funcionar como está escrito
└── SPEC.md
```

### Instalação

**curl (principal):**

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

- Baixa `gita` e `SHA256SUMS` de `releases/latest/download/`, confere o hash e instala em `~/.local/bin`, sem sudo. `GITA_VERSION` permite fixar uma versão.
- Todo o código fica dentro de `main()`, chamada na última linha. Assim, um download interrompido não executa pela metade.
- Não faz perguntas: com `curl | bash`, o stdin é o próprio script.
- Executado de dentro do clone, instala o `bin/gita` local. Serve para desenvolvimento, antes da primeira release.
- Exige repositório público.

**npm:**

```bash
npm install -g git-manager-accounts
```

- `package.json` com `"bin": {"gita": "bin/gita"}`, `"os": ["linux", "darwin"]`, `"files": ["bin", "completions"]`, sem dependências e sem `postinstall`.

`install.sh` detecta outro `gita` no `PATH` e avisa antes de instalar. Também avisa se `~/.local/bin` não estiver no `PATH`, mostrando a linha a adicionar.

Cuidados do Bash 3.2: sem arrays associativos, `mapfile`, `${x,,}` ou `local -n`. Com `set -u`, array vazio dá erro; usar `${arr[@]+"${arr[@]}"}`.

## 10. Testes

`shellcheck` sem avisos e `bats`. Cada teste usa `HOME` temporário, `GH_CONFIG_DIR` próprio e `gh`/`ssh` falsos. **Nenhum teste toca a configuração real do usuário nem a rede.** CI em Ubuntu e macOS, este com o `/bin/bash` do sistema.

Cenários obrigatórios:

1. `gita switch` alterna a conta global e o commit seguinte sai com o autor certo. Dois repositórios fixados com `--local` em contas diferentes mantêm cada um a sua, mesmo após uma troca global.
2. `git credential fill` devolve o login certo em cada repositório, mesmo com o helper do `gh` e `credential.helper = store` configurados antes.
3. `gita exec pessoal -- git commit` em repositório vinculado a `trabalho`: autor é `pessoal` e o `.git/config` fica idêntico byte a byte.
4. O mesmo com `.git/config` somente leitura e com um `credential.helper` local concorrente.
5. Dois `gita exec` simultâneos, contas diferentes: sem interferência.
6. `GIT_AUTHOR_EMAIL` definido: `status` sai com 6; `exec` ignora a variável.
7. Conta inexistente: código 3 e nenhum arquivo alterado.
8. `gita.account = ../../x` no repositório: rejeitado.
9. `gitlab.com` continua com o helper e a chave originais.
10. `exec` devolve o código de saída do comando e preserva argumentos com espaços, aspas e quebras de linha.
11. `setup` duas vezes não duplica o include; `uninstall` restaura o comportamento anterior.
12. O token falso não aparece em nenhuma saída, exceto na resposta de `__credential get`.
13. Tudo funciona em caminho com espaço e acento (ex.: `~/Ç/meu projeto`).
14. Worktree herda a conta do repositório principal; `gita exec` permite outra conta nele.
15. `switch` sem flag e com `--global` produzem o mesmo resultado, dentro e fora de repositório.
16. Troca global dentro de repositório fixado em outra conta: a global muda, o aviso aparece e o código é 6. Depois de `--local --clear`, o repositório segue a global.
17. Instalar a partir do `npm pack` em um prefixo temporário, rodar `setup` e apagar o prefixo: o `git credential fill` continua funcionando. `install.sh` cortado no meio não instala nada.

## 11. Fases

**Fase 1: contas HTTPS (o caso do usuário).** `setup`, `add`, `list`, `switch`, `status`, `__credential`, `install.sh`, `package.json` (sem publicar). Até a fase 3, **não** gravar `core.sshCommand` nem `ssh.variant` (nem no `main.gitconfig`, nem no `exec`), porque o `__ssh` ainda não existe. Enquanto isso, `switch` avisa se o remote for SSH.
*Pronto quando:* cenários 1, 2, 6 (parte do `status`), 7, 8, 11 (parte do `setup`), 12, 13, 15, 16 e 17 passam. Em 9, a parte do helper.

**Fase 2: agentes.** `exec`, `--json`, `help agents`, `AGENTS.md`, `CLAUDE.md`.
*Pronto quando:* cenários 3, 4, 5, 10, 14 e o restante do 6 passam.

**Fase 3: SSH e diagnóstico.** `__ssh`, `--ssh-key`, `doctor`, `remove`, `uninstall`.
*Pronto quando:* o restante de 9 e 11 passa e o `doctor` detecta cada problema listado.

**Fase 4: distribuição.** Release no GitHub com `SHA256SUMS`, publicação no npm (feita pelo usuário), autocompletar, README, CI em Ubuntu e macOS.

**Depois (não implementar agora):** regra por pasta com `includeIf "gitdir:~/trabalho/"`, `gita clone CONTA URL`, hook `pre-push` que confere a conta, atalho `.cmd` para PowerShell, pacote `.deb` e Homebrew.

## 12. O que já foi validado e o que falta

Testado em protótipo com git 2.43 e `gh` 2.89, com tokens falsos:
- `main.gitconfig` vence o helper do `gh` e o `store`, e não afeta outros hosts.
- A conta local (`--local`) vence a global, e `GITA_ACCOUNT` vence ambas.
- `GIT_CONFIG_COUNT` define autor e credencial mesmo com `.git/config` bloqueado e helper local concorrente.
- `gh auth token --user` devolve o token da conta pedida mesmo com `GH_TOKEN` definido.
- Um helper no `.git/config` que zera a lista **vence** o `gita` no uso normal. Por isso o `doctor` precisa checar.

A confirmar na implementação:
- **Nome no npm:** `gita` já está ocupado. `git-manager-accounts` estava livre em 29/12/2026; confirmar antes de publicar.
- **Keyring dentro do sandbox do Claude Code:** se `gh auth token` não alcançar o keyring, documentar a saída (rodar o push fora do sandbox).
- **SSH com várias chaves no agente:** com `IdentitiesOnly=yes`, uma chave do `~/.ssh/config` pode ser oferecida antes da escolhida. Testar com chaves reais e ajustar.
- **`gh` 2.45 (Ubuntu 24.04):** `gh auth status --json` pode não existir nessa versão. Ter alternativa pela saída em texto.

Limitação conhecida: o git descarta `GIT_CONFIG_COUNT` ao entrar em submódulos. Para commitar em um, rodar `gita exec` dentro dele.

## 13. Instruções para o Claude Code

1. Implemente só a fase pedida. Escreva os testes dela junto com o código.
2. Não rode `gita setup`, `switch --global` nem `install.sh` contra o `HOME` real sem o usuário pedir.
3. Se algo aqui se mostrar errado na prática, pare, mostre a evidência e proponha a mudança neste arquivo antes de seguir.
4. Ao fim da fase, mostre o resultado de `shellcheck` e `bats` e um roteiro curto para o usuário testar com as contas reais, com base no `TUTORIAL.md`. Se um comando ou saída mudar, atualize o tutorial.
