#!/usr/bin/env bats
# Fase 3: gita doctor detecta cada problema da seção 5 do SPEC.md.

load helpers/common

setup() { common_setup; }

healthy() {
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  ssh_key "$HOME/.ssh/id_pessoal" joao-pessoal
  ssh_key "$HOME/.ssh/id_trab" joao-empresa
  "$GITA" add pessoal --login joao-pessoal --name P --email p@x.com --ssh-key "$HOME/.ssh/id_pessoal"
  "$GITA" add trabalho --login joao-empresa --name T --email t@x.com --ssh-key "$HOME/.ssh/id_trab"
  new_repo "$HOME/r"
  cd "$HOME/r"
}

@test "doctor sem problemas: tudo ✓ e código 0" {
  healthy
  run "$GITA" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"✓ git "* ]]
  [[ "$output" == *"✓ gh 2.89.0"* ]]
  [[ "$output" == *"inclui"* ]]
  [[ "$output" == *"✓ git credential devolve joao-pessoal para https://github.com"* ]]
  [[ "$output" == *"✓ token válido: gh api user responde joao-pessoal"* ]]
  [[ "$output" == *"✓ ssh -T git@github.com → Hi joao-pessoal!"* ]]
  [[ "$output" != *"✗"* ]]
}

@test "doctor NOME confere outra conta" {
  healthy
  run "$GITA" doctor trabalho
  [ "$status" -eq 0 ]
  [[ "$output" == *"conta: trabalho (joao-empresa @ github.com)"* ]]
  [[ "$output" == *"Hi joao-empresa!"* ]]
  run "$GITA" doctor fantasma
  [ "$status" -eq 3 ]
}

@test "doctor: gh antigo" {
  healthy
  FAKE_GH_VERSION=2.30.0 run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ gh 2.30.0 é antigo"* ]]
}

@test "doctor: include ausente" {
  healthy
  git config --file "$HOME/.gitconfig" --unset include.path
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ ~/.gitconfig não inclui"* ]]
  [[ "$output" == *"correção: gita setup"* ]]
}

@test "doctor: caminho do executável deixou de existir" {
  healthy
  rm "$HOME/.config/git-manager-accounts/bin/gita"
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ cópia fixa ausente"* ]]
}

@test "doctor: credential helper no .git/config passa na frente do gita" {
  healthy
  git config credential.https://github.com.helper ''
  git config --add credential.https://github.com.helper '!f() { echo username=intruso; echo password=x; }; f'
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ o git não pede a senha ao gita (respondeu: intruso)"* ]]
  [[ "$output" == *"credential.https://github.com.helper"* ]]
}

@test "doctor: sem token no gh" {
  healthy
  rm "$GH_CONFIG_DIR/tokens/github.com/joao-pessoal"
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ sem token para joao-pessoal no gh"* ]]
  [[ "$output" == *"gh auth login"* ]]
}

@test "doctor: token de outra conta" {
  healthy
  # o token guardado para joao-pessoal pertence, na verdade, a joao-empresa
  token_of joao-empresa > "$GH_CONFIG_DIR/tokens/github.com/joao-pessoal"
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ o token de joao-pessoal responde como joao-empresa"* ]]
}

@test "doctor: chave SSH autentica outra conta" {
  healthy
  ssh_key "$HOME/.ssh/id_pessoal" joao-empresa
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ a chave SSH autentica como joao-empresa, não joao-pessoal"* ]]
}

@test "doctor: chave SSH sumiu" {
  healthy
  rm "$HOME/.ssh/id_pessoal"
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ chave SSH não encontrada"* ]]
}

@test "doctor: remote com alias SSH" {
  healthy
  git remote set-url origin git@github-work:exemplo/repo.git
  run "$GITA" doctor
  [[ "$output" == *"⚠ o remote origin usa o alias SSH github-work (→ github.com), que o gita não controla"* ]]
  [[ "$output" == *"git remote set-url origin git@github.com:exemplo/repo.git"* ]]
}

@test "doctor: remote SSH com conta sem chave" {
  two_accounts
  new_repo "$HOME/r"; cd "$HOME/r"
  git remote set-url origin git@github.com:exemplo/repo.git
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ este repositório usa remote SSH, mas a conta pessoal não tem chave SSH"* ]]
}

@test "doctor: core.sshCommand local vence o do gita" {
  healthy
  git config core.sshCommand "ssh -i /outra"
  run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ core.sshCommand efetivo não é o gita (ssh -i /outra, em .git/config)"* ]]
}

@test "doctor: outro gita no PATH" {
  healthy
  mkdir -p "$BATS_TEST_TMPDIR/outro"
  printf '#!/bin/sh\necho outra ferramenta\n' > "$BATS_TEST_TMPDIR/outro/gita"
  chmod +x "$BATS_TEST_TMPDIR/outro/gita"
  PATH="$BATS_TEST_TMPDIR/outro:$PATH" run "$GITA" doctor
  [[ "$output" == *"⚠ outro programa chamado gita no PATH: $BATS_TEST_TMPDIR/outro/gita"* ]]
}

@test "doctor: variáveis de ambiente que vencem a configuração" {
  healthy
  GIT_AUTHOR_EMAIL=x@y.z GIT_SSH_COMMAND=ssh run "$GITA" doctor
  [ "$status" -eq 6 ]
  [[ "$output" == *"✗ GIT_AUTHOR_EMAIL"* ]]
  [[ "$output" == *"✗ GIT_SSH_COMMAND"* ]]
}

@test "doctor não mostra o token" {
  healthy
  run "$GITA" doctor
  [[ "$output" != *"tok_SEGREDO"* ]]
  run bash -x "$GITA" doctor
  [[ "$output" != *"tok_SEGREDO"* ]]
}
