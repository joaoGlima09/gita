# Do zero a duas contas do GitHub no Ubuntu

Os exemplos usam as contas `pessoal` e `trabalho`. Troque logins e e-mails pelos seus.

> Todos os passos abaixo funcionam como estão escritos. Só a instalação pelo npm depende da publicação do pacote; até lá, use o `curl`.

## 1. Instalar o Git e o GitHub CLI

```bash
sudo apt update
sudo apt install git gh curl
gh --version
```

O `gh` precisa ser **2.40 ou mais novo**. O do Ubuntu 22.04 é antigo: nele, instale pelo [repositório oficial](https://github.com/cli/cli/blob/trunk/docs/install_linux.md).

## 2. Logar nas duas contas (só uma vez)

```bash
gh auth login --hostname github.com --git-protocol https --web
```

O terminal mostra um código e abre o navegador. Cole o código e autorize com a conta **pessoal**.

Rode **o mesmo comando de novo** e autorize com a conta de **trabalho**. O segundo login não apaga o primeiro.

> Antes de autorizar, confira no navegador qual conta está logada. Se for a errada, troque de conta no GitHub ou abra o endereço em uma janela anônima.

Confira se as duas aparecem:

```bash
gh auth status
```

## 3. Instalar o gita

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

Quando o pacote estiver publicado, também dará para instalar pelo npm:

```bash
npm install -g git-manager-accounts
```

O instalador também configura o autocompletar: `gita sw<Tab>` vira `gita switch`, e `gita switch <Tab>` mostra as suas contas.

Abra um terminal novo e teste com `gita --version`. Se aparecer "comando não encontrado", saia da sessão do Ubuntu e entre de novo.

## 4. Cadastrar as contas no gita

```bash
gita add pessoal  --login joao-pessoal --name "João Pedro" --email joao@gmail.com
gita add trabalho --login joao-empresa --name "João Pedro" --email joao@empresa.com
```

- `--login` é o nome de usuário no GitHub, como aparece no `gh auth status`.
- `--email` precisa estar cadastrado naquela conta do GitHub. Senão, os commits não aparecem no perfil.

A primeira conta cadastrada já fica ativa. Não é preciso rodar `git config user.name` nem `user.email`.

## 5. Trocar de conta

```bash
gita switch trabalho    # a máquina toda passa a usar trabalho
gita status             # mostra a conta e o e-mail em uso
```

Daí em diante, use o git normalmente:

```bash
git add .
git commit -m "minha alteração"
git push
```

Para voltar:

```bash
gita switch pessoal
```

## 6. Fixar uma conta em um projeto (opcional)

```bash
cd ~/projetos/api-da-empresa
gita switch trabalho --local
```

Esse projeto usa sempre `trabalho`, mesmo que você troque a conta global. Para desfazer:

```bash
gita switch --local --clear
```

## 7. Usar SSH (opcional)

Só é preciso se o remote do projeto for SSH (`git@github.com:...`). Com HTTPS, pule este passo.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_trabalho -C joao@empresa.com
gita add trabalho --ssh-key ~/.ssh/id_trabalho
```

Adicione o conteúdo de `~/.ssh/id_trabalho.pub` em <https://github.com/settings/keys>, logado com a conta de **trabalho**. Use sempre `git@github.com:...` no remote: o `gita` escolhe a chave da conta ativa.

## 8. Usar com Claude Code ou Codex

Rode `gita help agents` e cole o resultado no `AGENTS.md` ou `CLAUDE.md` do projeto. Depois é só pedir: *"faça o commit com a conta trabalho"*. O agente roda:

```bash
gita exec trabalho -- git commit -m "mensagem"
```

O `exec` usa a conta só naquele comando, sem trocar a sua.

## Resumo

| Quero | Comando |
|---|---|
| Trocar a conta da máquina | `gita switch trabalho` |
| Fixar a conta neste projeto | `gita switch trabalho --local` |
| Desafixar | `gita switch --local --clear` |
| Ver a conta em uso | `gita status` |
| Listar as contas | `gita list` |
| Usar uma conta em um só comando | `gita exec trabalho -- git push` |
| Conferir tudo | `gita doctor` |

## Se algo der errado

- **"Repository not found" ou erro 403 no push:** quase sempre é a conta errada. Rode `gita status` e, se não resolver, `gita doctor`.
- **Troquei, mas o projeto continua na outra conta:** ele está fixado. Rode `gita switch NOME --local` ou `gita switch --local --clear`.
- **Commit saiu com o autor errado e ainda não dei push:** troque a conta e rode `git commit --amend --reset-author --no-edit`. Corrige só o último commit.
- **O push pede usuário e senha:** veja se o remote é HTTPS com `git remote -v` e se a conta está logada com `gh auth status`.
