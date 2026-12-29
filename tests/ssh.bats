#!/usr/bin/env bats
# Fase 3: SSH, --ssh-key, remove e uninstall.

load helpers/common

setup() { common_setup; }

ssh_accounts() {
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  ssh_key "$HOME/.ssh/id_pessoal" joao-pessoal
  ssh_key "$HOME/.ssh/id trabalho ç" joao-empresa
  "$GITA" add pessoal --login joao-pessoal --name "João Pessoal" --email joao@pessoal.dev --ssh-key "$HOME/.ssh/id_pessoal"
  "$GITA" add trabalho --login joao-empresa --name "João Empresa" --email joao@empresa.com --ssh-key "$HOME/.ssh/id trabalho ç"
}

last_ssh_call() { tail -n 1 "$HOME/ssh.log"; }

@test "add --ssh-key grava o caminho absoluto e expande ~" {
  fake_gh_login github.com joao-pessoal 111
  ssh_key "$HOME/.ssh/id_ed25519" joao-pessoal
  "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com --ssh-key '~/.ssh/id_ed25519'
  [ "$(git config --file "$HOME/.config/git-manager-accounts/accounts/pessoal.gitconfig" gita.sshKey)" = "$HOME/.ssh/id_ed25519" ]
  cd "$HOME/.ssh"
  "$GITA" add pessoal --ssh-key id_ed25519
  [ "$(git config --file "$HOME/.config/git-manager-accounts/accounts/pessoal.gitconfig" gita.sshKey)" = "$HOME/.ssh/id_ed25519" ]
}

@test "add --ssh-key com arquivo inexistente ou .pub: erro 2" {
  fake_gh_login github.com joao-pessoal 111
  run "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com --ssh-key "$HOME/.ssh/nao-existe"
  [ "$status" -eq 2 ]
  [[ "$output" == *"ssh-keygen"* ]]
  ssh_key "$HOME/.ssh/id_x" joao-pessoal
  touch "$HOME/.ssh/id_x.pub"
  run "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com --ssh-key "$HOME/.ssh/id_x.pub"
  [ "$status" -eq 2 ]
  [[ "$output" == *"privada"* ]]
}

@test "add numa conta existente atualiza só o que foi informado" {
  two_accounts
  ssh_key "$HOME/.ssh/id_trab" joao-empresa
  run "$GITA" add trabalho --ssh-key "$HOME/.ssh/id_trab"
  [ "$status" -eq 0 ]
  [[ "$output" == *"conta trabalho atualizada (joao-empresa, joao@empresa.com)"* ]]
  f="$HOME/.config/git-manager-accounts/accounts/trabalho.gitconfig"
  [ "$(git config --file "$f" user.name)" = "João Empresa" ]
  [ "$(git config --file "$f" gita.sshKey)" = "$HOME/.ssh/id_trab" ]
  "$GITA" add trabalho --email novo@empresa.com
  [ "$(git config --file "$f" gita.sshKey)" = "$HOME/.ssh/id_trab" ]
  [ "$(git config --file "$f" user.email)" = novo@empresa.com ]
  "$GITA" add trabalho --ssh-key ''
  ! git config --file "$f" gita.sshKey
}

@test "main.gitconfig passa a ter core.sshCommand e ssh.variant" {
  two_accounts
  m="$HOME/.config/git-manager-accounts/main.gitconfig"
  [[ "$(git config --file "$m" core.sshCommand)" == "'$HOME/.config/git-manager-accounts/bin/gita' __ssh" ]]
  [ "$(git config --file "$m" ssh.variant)" = ssh ]
}

@test "push por SSH usa a chave da conta, inclusive com espaço e acento no caminho" {
  ssh_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  git remote set-url origin git@github.com:exemplo/repo.git
  run git ls-remote origin
  [[ "$(last_ssh_call)" == "CALL [-i] [$HOME/.ssh/id_pessoal] [-o] [IdentitiesOnly=yes] "*"[git@github.com]"* ]]
  "$GITA" switch trabalho --local
  run git ls-remote origin
  [[ "$(last_ssh_call)" == "CALL [-i] [$HOME/.ssh/id trabalho ç] [-o] [IdentitiesOnly=yes] "*"[git@github.com]"* ]]
}

@test "gitlab.com continua com a chave e o ssh originais (cenário 9, parte do SSH)" {
  ssh_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  git remote set-url origin git@gitlab.com:exemplo/repo.git
  run git ls-remote origin
  [[ "$(last_ssh_call)" == *"[git@gitlab.com]"* ]]
  [[ "$(last_ssh_call)" != *"[-i]"* ]]
  [[ "$(last_ssh_call)" != *"IdentitiesOnly"* ]]
}

@test "__ssh entende as opções que o git passa (-o, -p)" {
  ssh_accounts
  run "$GITA" __ssh -o SendEnv=GIT_PROTOCOL -p 2222 git@github.com "git-upload-pack 'x/y.git'"
  [[ "$(last_ssh_call)" == "CALL [-i] [$HOME/.ssh/id_pessoal] [-o] [IdentitiesOnly=yes] [-o] [SendEnv=GIT_PROTOCOL] [-p] [2222] [git@github.com] [git-upload-pack 'x/y.git']" ]]
  run "$GITA" __ssh -p 22 example.org ls
  [ "$(last_ssh_call)" = "CALL [-p] [22] [example.org] [ls]" ]
}

@test "conta sem chave SSH: __ssh falha com instrução e não chama o ssh" {
  two_accounts
  rm -f "$HOME/ssh.log"
  run "$GITA" __ssh git@github.com "git-upload-pack 'x'"
  [ "$status" -eq 4 ]
  [[ "$output" == *"--ssh-key"* ]]
  [[ "$output" == *"https://github.com"* ]]
  [ ! -e "$HOME/ssh.log" ]
}

@test "exec usa a chave SSH da conta pedida" {
  ssh_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  git remote set-url origin git@github.com:exemplo/repo.git
  export GIT_SSH_COMMAND="ssh -i /chave/errada"
  run "$GITA" exec trabalho -- git ls-remote origin
  [[ "$(last_ssh_call)" == "CALL [-i] [$HOME/.ssh/id trabalho ç] [-o] [IdentitiesOnly=yes] "* ]]
  [[ "$(last_ssh_call)" != *"/chave/errada"* ]]
}

@test "GIT_SSH_COMMAND definido: status sai com 6" {
  ssh_accounts
  GIT_SSH_COMMAND="ssh -i x" run "$GITA" status
  [ "$status" -eq 6 ]
  [[ "$output" == *"GIT_SSH_COMMAND"*"core.sshCommand"* ]]
}

@test "switch só avisa do remote SSH quando a conta não tem chave" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  git remote set-url origin git@github.com:exemplo/repo.git
  run "$GITA" switch trabalho --local
  [[ "$output" == *"não tem chave SSH"* ]]
  [[ "$output" == *"git remote set-url origin https://github.com/exemplo/repo.git"* ]]
  ssh_key "$HOME/.ssh/id_trab" joao-empresa
  "$GITA" add trabalho --ssh-key "$HOME/.ssh/id_trab"
  run "$GITA" switch trabalho --local
  [[ "$output" != *"SSH"* ]]
}

@test "remove recusa a conta global e exige --yes sem terminal" {
  two_accounts
  run "$GITA" remove pessoal --yes
  [ "$status" -eq 2 ]
  [[ "$output" == *"gita switch OUTRA"* ]]
  run "$GITA" remove trabalho
  [ "$status" -eq 2 ]
  [[ "$output" == *"--yes"* ]]
  [ -f "$HOME/.config/git-manager-accounts/accounts/trabalho.gitconfig" ]
}

@test "remove apaga só o cadastro e avisa se o repositório estava fixado" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  "$GITA" switch trabalho --local
  run "$GITA" remove trabalho --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"gh auth logout --hostname github.com --user joao-empresa"* ]]
  [[ "$output" == *"fixado em trabalho"* ]]
  [ ! -e "$HOME/.config/git-manager-accounts/accounts/trabalho.gitconfig" ]
  # continua logada no gh
  [ -f "$GH_CONFIG_DIR/tokens/github.com/joao-empresa" ]
  run "$GITA" list
  [[ "$output" != *"trabalho"* ]]
  # o push no repositório fixado falha em vez de usar outra conta
  run cred_fill "$HOME/r"
  [ "$status" -ne 0 ]
  [[ "$output" != *"username=joao-pessoal"* ]]
}

@test "uninstall restaura o comportamento anterior (cenário 11)" {
  printf '[user]\n\tname = Antigo\n\temail = antigo@x.com\n[credential]\n\thelper = store\n' > "$HOME/.gitconfig"
  printf 'https://antigo:senha-antiga@github.com\n' > "$HOME/.git-credentials"
  cp "$HOME/.gitconfig" "$BATS_TEST_TMPDIR/gitconfig.antes"
  new_repo "$HOME/r"
  run cred_fill "$HOME/r"
  [[ "$output" == *"username=antigo"* ]]

  ssh_accounts
  run cred_fill "$HOME/r"
  [[ "$output" == *"username=joao-pessoal"* ]]

  run "$GITA" uninstall
  [ "$status" -eq 2 ]
  run "$GITA" uninstall --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"git config --local --remove-section gita"* ]]
  cmp "$BATS_TEST_TMPDIR/gitconfig.antes" "$HOME/.gitconfig"
  run cred_fill "$HOME/r"
  [[ "$output" == *"username=antigo"* ]]
  ! git config --get core.sshCommand
  [ "$(git config --get user.email)" = antigo@x.com ]
  [ ! -e "$HOME/.config/git-manager-accounts/accounts" ]
  [ ! -e "$HOME/.config/git-manager-accounts/main.gitconfig" ]
  # backups ficam
  [ -n "$(ls "$HOME/.config/git-manager-accounts/backup")" ]
}

@test "uninstall preserva outros includes do ~/.gitconfig" {
  printf '[include]\n\tpath = ~/.gitconfig.local\n' > "$HOME/.gitconfig"
  two_accounts
  "$GITA" uninstall --yes
  [ "$(git config --file "$HOME/.gitconfig" --get-all include.path)" = "~/.gitconfig.local" ]
}
