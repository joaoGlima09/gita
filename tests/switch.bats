#!/usr/bin/env bats
# Fase 1: setup, add, list, switch.

load helpers/common

setup() { common_setup; }

@test "setup duas vezes não duplica o include (cenário 11, parte do setup)" {
  printf '[user]\n\tname = Antigo\n\temail = antigo@x.com\n' > "$HOME/.gitconfig"
  run "$GITA" setup
  [ "$status" -eq 0 ]
  cp "$HOME/.config/git-manager-accounts/main.gitconfig" "$BATS_TEST_TMPDIR/main1"
  run "$GITA" setup
  [ "$status" -eq 0 ]
  [ "$(git config --global --get-all include.path | wc -l | tr -d ' ')" = 1 ]
  cmp "$BATS_TEST_TMPDIR/main1" "$HOME/.config/git-manager-accounts/main.gitconfig"
  # nada existente foi apagado
  [ "$(git config --file "$HOME/.gitconfig" user.email)" = antigo@x.com ]
  # backup feito uma vez
  [ "$(ls "$HOME/.config/git-manager-accounts/backup" | wc -l | tr -d ' ')" = 1 ]
  # diretório com modo 700
  [ "$(cd "$HOME/.config" && ls -ld git-manager-accounts | cut -c1-10)" = drwx------ ]
}

@test "add sem terminal exige as flags que faltam (erro 2)" {
  fake_gh_login github.com joao-pessoal 111
  run "$GITA" add pessoal --login joao-pessoal --name "João"
  [ "$status" -eq 2 ]
  [[ "$output" == *"--email"* ]]
  # sugere o e-mail noreply
  [[ "$output" == *"111+joao-pessoal@users.noreply.github.com"* ]]
  run "$GITA" add pessoal --name "João" --email a@b.c
  [ "$status" -eq 2 ]
  [[ "$output" == *"--login"* ]]
  [[ "$output" == *"joao-pessoal"* ]]
}

@test "add de login que não está no gh: erro 4 com gh auth login" {
  run "$GITA" add pessoal --login ninguem --name N --email n@x.com
  [ "$status" -eq 4 ]
  [[ "$output" == *"gh auth login"* ]]
  [ ! -e "$HOME/.config/git-manager-accounts/accounts/pessoal.gitconfig" ]
}

@test "a primeira conta adicionada vira a global" {
  two_accounts
  [ "$(git config --get gita.account)" = pessoal ]
  [ "$(git config --get user.email)" = joao@pessoal.dev ]
  run "$GITA" list
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "* pessoal"*"joao-pessoal"*"(global)" ]]
  [[ "${lines[1]}" == "  trabalho"*"joao-empresa"* ]]
}

@test "switch global troca o autor; repositórios fixados mantêm a sua conta (cenário 1)" {
  two_accounts
  new_repo "$HOME/livre"
  commit_in "$HOME/livre"
  [ "$(author_of_head "$HOME/livre")" = "João Pessoal <joao@pessoal.dev>" ]

  run "$GITA" switch trabalho
  [ "$status" -eq 0 ]
  [[ "$output" == *"✓ trabalho (joao-empresa, joao@empresa.com) agora é a conta global"* ]]
  commit_in "$HOME/livre"
  [ "$(author_of_head "$HOME/livre")" = "João Empresa <joao@empresa.com>" ]

  new_repo "$HOME/a"; new_repo "$HOME/b"
  (cd "$HOME/a" && "$GITA" switch pessoal --local)
  (cd "$HOME/b" && "$GITA" switch trabalho --local)
  "$GITA" switch pessoal
  "$GITA" switch trabalho
  commit_in "$HOME/a"; commit_in "$HOME/b"
  [ "$(author_of_head "$HOME/a")" = "João Pessoal <joao@pessoal.dev>" ]
  [ "$(author_of_head "$HOME/b")" = "João Empresa <joao@empresa.com>" ]
}

@test "switch --local diz o escopo e fora de repositório é erro 5" {
  two_accounts
  new_repo "$HOME/Ç/meu projeto"
  cd "$HOME/Ç/meu projeto"
  run "$GITA" switch trabalho --local
  [ "$status" -eq 0 ]
  [[ "$output" == *"✓ trabalho (joao-empresa, joao@empresa.com) fixada em ~/Ç/meu projeto"* ]]
  cd "$HOME"
  run "$GITA" switch trabalho --local
  [ "$status" -eq 5 ]
}

@test "--global e --local juntos: erro 2" {
  two_accounts
  run "$GITA" switch trabalho --global --local
  [ "$status" -eq 2 ]
}

@test "conta inexistente: erro 3, lista as contas e não altera nada (cenário 7)" {
  two_accounts
  new_repo "$HOME/r"
  before=$(snapshot_home)
  cd "$HOME/r"
  run "$GITA" switch fantasma
  [ "$status" -eq 3 ]
  [[ "$output" == *"pessoal"*"trabalho"* ]]
  run "$GITA" switch fantasma --local
  [ "$status" -eq 3 ]
  [ "$before" = "$(snapshot_home)" ]
}

@test "switch sem flag e com --global dão o mesmo resultado (cenário 15)" {
  two_accounts
  new_repo "$HOME/r"
  main="$HOME/.config/git-manager-accounts/main.gitconfig"
  out=() i=0
  for where in "$HOME" "$HOME/r"; do
    for flag in "" "--global"; do
      "$GITA" switch pessoal >/dev/null 2>&1
      cd "$where"
      run "$GITA" switch trabalho $flag
      [ "$status" -eq 0 ]
      out+=("$output")
      cp "$main" "$BATS_TEST_TMPDIR/main.$i"; i=$((i + 1))
      [ "$(cd "$HOME" && git config --get gita.account)" = trabalho ]
      [ "$(git config --get user.email)" = joao@empresa.com ]
    done
  done
  [ "${out[0]}" = "${out[1]}" ]
  [ "${out[2]}" = "${out[3]}" ]
  [ "${out[0]}" = "${out[2]}" ]
  for i in 1 2 3; do cmp "$BATS_TEST_TMPDIR/main.0" "$BATS_TEST_TMPDIR/main.$i"; done
}

@test "switch global também troca a conta ativa do gh" {
  two_accounts
  "$GITA" switch trabalho
  grep -q '^    user: joao-empresa$' "$GH_CONFIG_DIR/hosts.yml"
  "$GITA" switch pessoal
  grep -q '^    user: joao-pessoal$' "$GH_CONFIG_DIR/hosts.yml"
}

@test "troca global dentro de repositório fixado: aplica, avisa e sai com 6 (cenário 16)" {
  two_accounts
  new_repo "$HOME/r"
  cd "$HOME/r"
  "$GITA" switch trabalho --local
  run "$GITA" switch pessoal
  [ "$status" -eq 6 ]
  [[ "$output" == *"✓ pessoal (joao-pessoal, joao@pessoal.dev) agora é a conta global"* ]]
  [[ "$output" == *"fixado em trabalho e continua usando essa conta"* ]]
  [[ "$output" == *"gita switch pessoal --local"* ]]
  [[ "$output" == *"gita switch --local --clear"* ]]
  [ "$(cd "$HOME" && git config --get gita.account)" = pessoal ]
  [ "$(git config --get user.email)" = joao@empresa.com ]

  run "$GITA" switch --local --clear
  [ "$status" -eq 0 ]
  [ "$(git config --get gita.account)" = pessoal ]
  [ "$(git config --get user.email)" = joao@pessoal.dev ]
  ! git config --local --get user.email
  "$GITA" switch trabalho
  [ "$(git config --get user.email)" = joao@empresa.com ]
}

@test "user.email local gravado à mão também gera o aviso" {
  two_accounts
  new_repo "$HOME/r"
  cd "$HOME/r"
  git config user.email manual@x.com
  run "$GITA" switch trabalho
  [ "$status" -eq 6 ]
  [[ "$output" == *"manual@x.com"* ]]
  [[ "$output" == *"gita switch trabalho --local"* ]]
}

@test "user.email global gravado depois do include: switch acusa o arquivo (erro 6)" {
  two_accounts
  printf '[user]\n\temail = depois@x.com\n' >> "$HOME/.gitconfig"
  run "$GITA" switch trabalho
  [ "$status" -eq 6 ]
  [[ "$output" == *"depois@x.com"* ]]
  [[ "$output" == *".gitconfig"* ]]
}

@test "switch --local sem permissão de escrita: erro 7 sugerindo gita exec" {
  [ "$(id -u)" != 0 ] || skip "root ignora permissões"
  two_accounts
  new_repo "$HOME/r"
  chmod a-w "$HOME/r/.git/config" "$HOME/r/.git"
  cd "$HOME/r"
  run "$GITA" switch trabalho --local
  chmod u+w "$HOME/r/.git" "$HOME/r/.git/config"
  [ "$status" -eq 7 ]
  [[ "$output" == *"gita exec trabalho"* ]]
}

@test "switch avisa quando o remote é SSH" {
  two_accounts
  new_repo "$HOME/r"
  git -C "$HOME/r" remote set-url origin git@github.com:exemplo/repo.git
  cd "$HOME/r"
  run "$GITA" switch trabalho --local
  [ "$status" -eq 0 ]
  [[ "$output" == *"usa SSH"* ]]
  [[ "$output" == *"git remote set-url origin https://github.com/exemplo/repo.git"* ]]
}

@test "--local --clear remove as chaves de assinatura que o gita gravou" {
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com
  "$GITA" add trabalho --login joao-empresa --name T --email t@x.com --signing-key ABCDEF
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  [ "$(git config --local user.signingkey)" = ABCDEF ]
  "$GITA" switch pessoal --local
  ! git config --local --get user.signingkey
  ! git config --local --get commit.gpgsign
}
