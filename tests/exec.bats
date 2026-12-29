#!/usr/bin/env bats
# Fase 2: exec, --json, help agents.

load helpers/common

setup() { common_setup; }

@test "exec pessoal em repositório vinculado a trabalho: autor pessoal e .git/config intacto (cenário 3)" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  cp .git/config "$BATS_TEST_TMPDIR/config.antes"
  printf 'x\n' > a.txt; git add a.txt
  run "$GITA" exec pessoal -- git commit -q -m "feat: teste"
  [ "$status" -eq 0 ]
  [ "$(author_of_head .)" = "João Pessoal <joao@pessoal.dev>" ]
  [ "$(git log -1 --format='%cn <%ce>')" = "João Pessoal <joao@pessoal.dev>" ]
  cmp "$BATS_TEST_TMPDIR/config.antes" .git/config
  # sem exec, o repositório continua em trabalho
  commit_in .
  [ "$(author_of_head .)" = "João Empresa <joao@empresa.com>" ]
}

@test "exec com .git/config somente leitura e credential.helper local concorrente (cenário 4)" {
  [ "$(id -u)" != 0 ] || skip "root ignora permissões"
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  git config credential.helper '!f() { echo username=intruso; echo password=errada; }; f'
  git config --add credential.https://github.com.helper ''
  git config --add credential.https://github.com.helper '!f() { echo username=intruso2; echo password=errada2; }; f'
  cp .git/config "$BATS_TEST_TMPDIR/config.antes"
  chmod a-w .git/config
  printf 'x\n' > a.txt; git add a.txt
  run "$GITA" exec pessoal -- git commit -q -m "teste"
  [ "$status" -eq 0 ]
  [ "$(author_of_head .)" = "João Pessoal <joao@pessoal.dev>" ]
  run "$GITA" exec pessoal -- sh -c "printf 'protocol=https\nhost=github.com\n\n' | git credential fill"
  chmod u+w .git/config
  [ "$status" -eq 0 ]
  [[ "$output" == *"username=joao-pessoal"* ]]
  [[ "$output" == *"password=$(token_of joao-pessoal)"* ]]
  [[ "$output" != *"intruso"* ]]
  cmp "$BATS_TEST_TMPDIR/config.antes" .git/config
}

@test "dois exec simultâneos com contas diferentes não interferem (cenário 5)" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  loop() {
    local acc=$1 want=$2 i
    for i in 1 2 3 4 5 6 7 8 9 10; do
      "$GITA" exec "$acc" -- sh -c "printf 'protocol=https\nhost=github.com\n\n' | git credential fill" | grep '^username=' >> "$BATS_TEST_TMPDIR/$acc.out"
      "$GITA" exec "$acc" -- git config user.email >> "$BATS_TEST_TMPDIR/$acc.email"
    done
  }
  loop pessoal joao-pessoal &
  loop trabalho joao-empresa &
  wait
  [ "$(sort -u "$BATS_TEST_TMPDIR/pessoal.out")" = "username=joao-pessoal" ]
  [ "$(sort -u "$BATS_TEST_TMPDIR/trabalho.out")" = "username=joao-empresa" ]
  [ "$(wc -l < "$BATS_TEST_TMPDIR/pessoal.out" | tr -d ' ')" = 10 ]
  [ "$(sort -u "$BATS_TEST_TMPDIR/pessoal.email")" = "joao@pessoal.dev" ]
  [ "$(sort -u "$BATS_TEST_TMPDIR/trabalho.email")" = "joao@empresa.com" ]
}

@test "exec ignora GIT_AUTHOR_EMAIL e afins (cenário 6, parte do exec)" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  export GIT_AUTHOR_EMAIL=outro@x.com GIT_AUTHOR_NAME=Outro GIT_COMMITTER_EMAIL=outro@x.com GIT_COMMITTER_NAME=Outro
  printf 'x\n' > a.txt; git add a.txt
  run "$GITA" exec trabalho -- git commit -q -m teste
  [ "$status" -eq 0 ]
  [ "$(author_of_head .)" = "João Empresa <joao@empresa.com>" ]
  [ "$(git log -1 --format='%cn <%ce>')" = "João Empresa <joao@empresa.com>" ]
}

@test "exec devolve o código de saída e preserva argumentos e stdin (cenário 10)" {
  two_accounts
  run "$GITA" exec pessoal -- sh -c 'exit 42'
  [ "$status" -eq 42 ]
  run "$GITA" exec pessoal -- printf '[%s]' "a b" 'c"d' "e'f" $'g\nh' '' '$HOME' '*'
  [ "$status" -eq 0 ]
  [ "$output" = "[a b][c\"d][e'f][g"$'\n'"h][][\$HOME][*]" ]
  run bash -c "printf 'linha 1\nlinha 2\n' | '$GITA' exec pessoal -- cat"
  [ "$output" = $'linha 1\nlinha 2' ]
  run "$GITA" exec pessoal -- false
  [ "$status" -eq 1 ]
}

@test "falhas do próprio exec saem com 125" {
  two_accounts
  run "$GITA" exec fantasma -- true
  [ "$status" -eq 125 ]
  [[ "$output" == *"pessoal"*"trabalho"* ]]
  run "$GITA" exec pessoal true
  [ "$status" -eq 125 ]
  [[ "$output" == *"--"* ]]
  run "$GITA" exec pessoal --
  [ "$status" -eq 125 ]
  run "$GITA" exec pessoal -- comando-que-nao-existe-xyz
  [ "$status" -eq 125 ]
  run "$GITA" exec ../x -- true
  [ "$status" -eq 125 ]
}

@test "exec soma ao GIT_CONFIG_COUNT existente" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=meu.valor GIT_CONFIG_VALUE_0=preservado
  run "$GITA" exec trabalho -- git config meu.valor
  [ "$output" = preservado ]
  run "$GITA" exec trabalho -- git config user.email
  [ "$output" = joao@empresa.com ]
}

@test "worktree herda a conta do repositório principal; exec permite outra (cenário 14)" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  commit_in .
  git worktree add -q "$HOME/wt ç" -b outro
  cd "$HOME/wt ç"
  commit_in .
  [ "$(author_of_head .)" = "João Empresa <joao@empresa.com>" ]
  run cred_fill "$HOME/wt ç"
  [[ "$output" == *"username=joao-empresa"* ]]
  printf 'y\n' > b.txt; git add b.txt
  "$GITA" exec pessoal -- git commit -q -m outro
  [ "$(author_of_head .)" = "João Pessoal <joao@pessoal.dev>" ]
  run "$GITA" status
  [[ "$output" == *"escopo:  local"* ]]
}

@test "GH_TOKEN só para o gh ou com --with-token; o token não vaza para outros comandos" {
  two_accounts
  export GH_TOKEN=token-antigo-do-shell
  run "$GITA" exec trabalho -- env
  [ "$status" -eq 0 ]
  [[ "$output" != *"tok_SEGREDO"* ]]
  [[ "$output" != *"GH_TOKEN="* ]]
  [[ "$output" == *"GITA_ACCOUNT=trabalho"* ]]
  run "$GITA" exec trabalho --with-token -- sh -c 'test "$GH_TOKEN" = "$(cat "$GH_CONFIG_DIR/tokens/github.com/joao-empresa")" && echo certo'
  [ "$output" = certo ]
  # o gh falso identifica a conta pelo GH_TOKEN
  run "$GITA" exec trabalho -- gh api user --jq .id
  [ "$output" = 222 ]
  run "$GITA" exec pessoal -- gh api user --jq .id
  [ "$output" = 111 ]
}

@test "exec não herda a assinatura de commits de outra conta fixada" {
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com
  "$GITA" add trabalho --login joao-empresa --name T --email t@x.com --signing-key CHAVE-INEXISTENTE
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  printf 'x\n' > a.txt; git add a.txt
  run "$GITA" exec pessoal -- git commit -q -m teste
  [ "$status" -eq 0 ]
  [ "$(author_of_head .)" = "P <p@x.com>" ]
}

@test "status --json" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  run "$GITA" status --json
  [ "$status" -eq 0 ]
  [ "$output" = '{"schema":1,"account":"pessoal","login":"joao-pessoal","host":"github.com","scope":"global","origin":"~/.config/git-manager-accounts/accounts/pessoal.gitconfig","name":"João Pessoal","email":"joao@pessoal.dev","gh":"joao-pessoal","ok":true,"problems":[]}' ]
  # gh trocado por fora: divergência
  gh auth switch --hostname github.com --user joao-empresa 2>/dev/null
  run "$GITA" status --json
  [ "$status" -eq 6 ]
  [[ "$output" == *'"gh":"joao-empresa","ok":false,"problems":["a conta ativa do gh é joao-empresa, não joao-pessoal. Rode: gita switch pessoal"]}' ]]
  # stdout é só o JSON, em uma linha
  run bash -c "'$GITA' status --json 2>/dev/null | wc -l"
  [ "$(echo "$output" | tr -d ' ')" = 1 ]
}

@test "status --json escapa aspas e barras, e mostra o exec" {
  fake_gh_login github.com joao-pessoal 111
  "$GITA" add pessoal --login joao-pessoal --name 'João "JP" \ Lima' --email p@x.com
  run "$GITA" status --json
  [[ "$output" == *'"name":"João \"JP\" \\ Lima"'* ]]
  run "$GITA" exec pessoal -- "$GITA" status --json
  [[ "$output" == *'"scope":"env"'* ]]
  if command -v python3 >/dev/null; then
    "$GITA" status --json | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["schema"]==1'
  fi
}

@test "status --json sem conta: JSON com ok=false e código 3" {
  run "$GITA" status --json
  [ "$status" -eq 3 ]
  [[ "$output" == '{"schema":1,"account":null,'*'"ok":false,"problems":["nenhuma conta ativa'* ]]
}

@test "status --json com GIT_AUTHOR_EMAIL sai com 6" {
  two_accounts
  "$GITA" switch pessoal
  GIT_AUTHOR_EMAIL=x@y.z run "$GITA" status --json
  [ "$status" -eq 6 ]
  [[ "$output" == *'"ok":false'*'GIT_AUTHOR_EMAIL'* ]]
}

@test "list --json" {
  two_accounts
  run "$GITA" list --json
  [ "$status" -eq 0 ]
  [ "$output" = '{"schema":1,"accounts":[{"name":"pessoal","login":"joao-pessoal","host":"github.com","email":"joao@pessoal.dev","active":true,"default":true},{"name":"trabalho","login":"joao-empresa","host":"github.com","email":"joao@empresa.com","active":false,"default":false}]}' ]
  run "$GITA" list --json
  rm -rf "$HOME/.config/git-manager-accounts/accounts"
  run "$GITA" list --json
  [ "$output" = '{"schema":1,"accounts":[]}' ]
}

@test "help agents imprime o bloco para AGENTS.md" {
  run "$GITA" help agents
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "## Contas do GitHub" ]
  [[ "$output" == *"gita status --json"* ]]
  [[ "$output" == *"gita exec CONTA -- git commit"* ]]
  [[ "$output" == *"Não tente outra conta."* ]]
}

@test "nenhum comando espera entrada sem terminal" {
  command -v timeout >/dev/null 2>&1 || skip "sem o comando timeout"
  fake_gh_login github.com joao-pessoal 111
  run timeout 10 "$GITA" add pessoal < /dev/null
  [ "$status" -eq 2 ]
}
