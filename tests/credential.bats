#!/usr/bin/env bats
# Fase 1: credential helper, status, segurança, caminhos.

load helpers/common

setup() { common_setup; }

@test "credential fill devolve o login certo em cada repositório, vencendo gh e store (cenário 2)" {
  git config --global credential.https://github.com.helper ''
  git config --global --add credential.https://github.com.helper '!gh auth git-credential'
  git config --global credential.helper store
  printf 'https://intruso:senha-errada@github.com\nhttps://lab:senha-lab@gitlab.com\n' > "$HOME/.git-credentials"
  two_accounts
  new_repo "$HOME/a"; new_repo "$HOME/b"
  (cd "$HOME/b" && "$GITA" switch trabalho --local)

  run cred_fill "$HOME/a"
  [ "$status" -eq 0 ]
  [[ "$output" == *"username=joao-pessoal"* ]]
  [[ "$output" == *"password=$(token_of joao-pessoal)"* ]]

  run cred_fill "$HOME/b"
  [[ "$output" == *"username=joao-empresa"* ]]
  [[ "$output" == *"password=$(token_of joao-empresa)"* ]]

  # usuário embutido na URL é substituído
  run bash -c "cd '$HOME/b' && printf 'url=https://outro@github.com/x/y.git\n\n' | git credential fill"
  [[ "$output" == *"username=joao-empresa"* ]]

  # o gh helper nunca foi chamado como credential helper
  ! grep -q 'git-credential' "$GH_CONFIG_DIR/calls.log"
}

@test "gitlab.com continua com o helper original (cenário 9, parte do helper)" {
  git config --global credential.helper store
  printf 'https://lab:senha-lab@gitlab.com\n' > "$HOME/.git-credentials"
  two_accounts
  new_repo "$HOME/r"
  run cred_fill "$HOME/r" gitlab.com
  [ "$status" -eq 0 ]
  [[ "$output" == *"username=lab"* ]]
  [[ "$output" == *"password=senha-lab"* ]]
}

@test "GITA_ACCOUNT vence a conta local e a global" {
  two_accounts
  new_repo "$HOME/r"
  (cd "$HOME/r" && "$GITA" switch pessoal --local)
  run env GITA_ACCOUNT=trabalho bash -c "cd '$HOME/r' && printf 'protocol=https\nhost=github.com\n\n' | git credential fill"
  [[ "$output" == *"username=joao-empresa"* ]]
}

@test "sem token: __credential explica em stderr e responde quit=1" {
  two_accounts
  rm "$GH_CONFIG_DIR/tokens/github.com/joao-pessoal"
  run bash -c "printf 'protocol=https\nhost=github.com\n\n' | '$GITA' __credential get 2>/dev/null"
  [ "$status" -eq 0 ]
  [ "$output" = "quit=1" ]
  run bash -c "printf 'protocol=https\nhost=github.com\n\n' | '$GITA' __credential get 2>&1 >/dev/null"
  [[ "$output" == *"gh auth login"* ]]
  new_repo "$HOME/r"
  run cred_fill "$HOME/r"
  [ "$status" -ne 0 ]
  [[ "$output" != *"username="* ]]
}

@test "host diferente do da conta: quit=1" {
  two_accounts
  run bash -c "printf 'protocol=https\nhost=ghe.empresa.com\n\n' | '$GITA' __credential get"
  [[ "$output" == *"quit=1"* ]]
  [[ "$output" != *"password="* ]]
}

@test "store e erase só consomem a entrada" {
  run bash -c "printf 'protocol=https\nhost=github.com\nusername=x\npassword=y\n\n' | '$GITA' __credential store"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run bash -c "printf 'protocol=https\nhost=github.com\n\n' | '$GITA' __credential erase"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "gita.account = ../../x no repositório é rejeitado (cenário 8)" {
  two_accounts
  # arquivo que seria lido se o nome fosse usado como caminho
  mkdir -p "$HOME/.config"
  printf '[gita]\n\tlogin = joao-pessoal\n\thost = github.com\n[user]\n\temail = mal@x.com\n' > "$HOME/.config/x.gitconfig"
  new_repo "$HOME/r"
  git -C "$HOME/r" config gita.account ../../x
  cd "$HOME/r"
  run "$GITA" status
  [ "$status" -eq 3 ]
  [[ "$output" == *"inválido"* ]]
  run cred_fill "$HOME/r"
  [ "$status" -ne 0 ]
  [[ "$output" != *"password="* ]]
  run bash -c "printf 'protocol=https\nhost=github.com\n\n' | '$GITA' __credential get"
  [[ "$output" == *"inválido"* ]]
  [[ "$output" == *"quit=1"* ]]
}

@test "status coerente sai com 0; GIT_AUTHOR_EMAIL definido sai com 6 (cenário 6, parte do status)" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  run "$GITA" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"conta:   pessoal (joao-pessoal @ github.com)"* ]]
  [[ "$output" == *"escopo:  global"* ]]
  [[ "$output" == *"autor:   João Pessoal <joao@pessoal.dev>"* ]]
  [[ "$output" == *"tudo coerente"* ]]

  GIT_AUTHOR_EMAIL=outro@x.com run "$GITA" status
  [ "$status" -eq 6 ]
  [[ "$output" == *"GIT_AUTHOR_EMAIL"* ]]
  [[ "$output" == *"unset GIT_AUTHOR_EMAIL"* ]]
}

@test "status detecta user.email editado à mão" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  git config user.email editado@x.com
  run "$GITA" status
  [ "$status" -eq 6 ]
  [[ "$output" == *"escopo:  local"* ]]
  [[ "$output" == *"editado@x.com"* ]]
}

@test "status não acessa a rede (não chama gh api nem gh auth status)" {
  two_accounts
  : > "$GH_CONFIG_DIR/calls.log"
  "$GITA" status
  [ ! -s "$GH_CONFIG_DIR/calls.log" ]
}

@test "o token nunca aparece fora do __credential get (cenário 12)" {
  git config --global credential.helper store
  all=""
  capture() { all="$all$("$@" 2>&1 || true)"$'\n'; }
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  capture "$GITA" setup
  capture "$GITA" add pessoal --login joao-pessoal --name P
  capture "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com
  capture "$GITA" add trabalho --login joao-empresa --name T --email t@x.com
  new_repo "$HOME/r"; cd "$HOME/r"
  capture "$GITA" switch trabalho
  capture "$GITA" switch pessoal --local
  capture "$GITA" switch trabalho
  capture "$GITA" status
  capture "$GITA" list
  capture "$GITA" switch --local --clear
  capture "$GITA" switch fantasma
  capture bash -x "$GITA" status
  [[ "$all" != *"tok_SEGREDO"* ]]
  # nem em arquivos do gita, nem no ~/.gitconfig, nem no store
  ! grep -rq tok_SEGREDO "$HOME/.config/git-manager-accounts" "$HOME/.gitconfig" "$HOME/r/.git/config"
  [ ! -e "$HOME/.git-credentials" ] || ! grep -q tok_SEGREDO "$HOME/.git-credentials"
}

@test "tudo funciona em caminho com espaço e acento (cenário 13)" {
  two_accounts
  new_repo "$HOME/Ç/meu projeto"
  cd "$HOME/Ç/meu projeto"
  "$GITA" switch trabalho --local
  commit_in .
  [ "$(author_of_head .)" = "João Empresa <joao@empresa.com>" ]
  run cred_fill "$HOME/Ç/meu projeto"
  [[ "$output" == *"username=joao-empresa"* ]]
  # a cópia fixa mora num caminho com espaço e acento e é a que o git chama
  [[ "$(git config --get-urlmatch credential.helper https://github.com)" == *"casa ç/joão"*"__credential" ]]
}
