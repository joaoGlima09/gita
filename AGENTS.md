# AGENTS.md

Instruções para agentes de IA (Claude Code, Codex e outros) que trabalham neste repositório.

## O projeto

`gita` (Git Manager Accounts) alterna entre contas do GitHub já logadas no `gh`. O objetivo principal é **nunca commitar ou dar push com a conta errada**. A especificação completa, com as decisões de arquitetura e as fases, está em [SPEC.md](SPEC.md). Leia antes de mudar o comportamento.

## Regras

1. Implemente só a fase pedida (seção 11 do `SPEC.md`) e escreva os testes junto com o código.
2. Não rode `gita setup`, `gita switch` sem `--local`, nem `install.sh` contra o `HOME` real sem o usuário pedir. Os testes nunca tocam a configuração real nem a rede.
3. Se algo do `SPEC.md` se mostrar errado na prática, pare, mostre a evidência e proponha a mudança no arquivo antes de seguir.
4. Ao fim de cada fase, mostre o resultado de `shellcheck` e `bats` e um roteiro curto para testar com contas reais. Se um comando ou saída mudar, atualize o `TUTORIAL.md` e os dois READMEs.

## Código

- `bin/gita` é um único arquivo em **Bash compatível com 3.2** (o do macOS): sem arrays associativos, `mapfile`, `${x,,}`, `local -n` ou `${!var+x}`. Com `set -u`, use `${arr[@]+"${arr[@]}"}` para arrays que podem estar vazios.
- Sem `eval`. Expansões sempre entre aspas. Comandos montados em arrays.
- Arquivos de configuração são lidos e gravados com `git config --file`, nunca com `sed` ou `grep`.
- Token nunca em arquivo, log, mensagem, argumento de processo ou saída `--json`.
- Dados vão para stdout; avisos e erros para stderr. Mensagens em português, terminando com o comando que resolve.
- Respeite os códigos de saída da seção 6 do `SPEC.md`.

## Testes

```bash
shellcheck bin/gita install.sh tests/helpers/bin/gh tests/helpers/bin/ssh
shellcheck -s bash tests/helpers/common.bash
bats tests/
```

Cada teste usa um `HOME` temporário (com espaço e acento no caminho), um `GH_CONFIG_DIR` próprio e o `gh` e o `ssh` falsos de `tests/helpers/bin/`.

## Commits

Use [Conventional Commits](https://www.conventionalcommits.org/pt-br/), com a descrição em português: `feat:`, `fix:`, `docs:`, `test:`, `build:`, `ci:`, `refactor:`, `chore:`.

## Contas do GitHub
Esta máquina tem mais de uma conta, gerenciadas pelo `gita`.
- Antes do primeiro commit, rode `gita status --json` e confira `account` e `email`.
- Se eu pedir uma conta específica, use `gita exec CONTA -- git commit ...` e o mesmo para `git push` e `gh`.
- Não rode `git config user.*` nem `gh auth switch`.
- `gita switch CONTA` muda a máquina toda: só rode se eu pedir para trocar de conta. Para fixar um repositório, use `gita switch CONTA --local`.
- Se o `gita` falhar, pare e me avise. Não tente outra conta.
