#!/usr/bin/env bats
# Fase 4: autocompletar.

load helpers/common

setup() { common_setup; }

# complete_words "gita switch " -> imprime as sugestões do bash
complete_words() {
  # shellcheck disable=SC1091
  source "$REPO_ROOT/completions/gita.bash"
  local line=$1
  read -r -a COMP_WORDS <<< "$line"
  case "$line" in *" ") COMP_WORDS+=("") ;; esac
  COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
  _gita
  printf '%s\n' "${COMPREPLY[@]+"${COMPREPLY[@]}"}"
}

@test "bash: completa os comandos" {
  run complete_words "gita sw"
  [ "$output" = switch ]
  run complete_words "gita "
  [[ "$output" == *"doctor"* ]]
  [[ "$output" == *"exec"* ]]
}

@test "bash: completa os nomes das contas" {
  two_accounts
  run complete_words "gita switch "
  [[ "$output" == *"pessoal"* ]]
  [[ "$output" == *"trabalho"* ]]
  [[ "$output" == *"--local"* ]]
  run complete_words "gita switch tra"
  [ "$output" = trabalho ]
  run complete_words "gita exec p"
  [ "$output" = pessoal ]
}

@test "bash: depois do -- no exec, completa comandos" {
  two_accounts
  run complete_words "gita exec trabalho -- gi"
  [[ "$output" == *"git"* ]]
  [[ "$output" != *"pessoal"* ]]
}

@test "bash: flags de add e status" {
  run complete_words "gita add trabalho --ss"
  [ "$output" = --ssh-key ]
  run complete_words "gita status --"
  [ "$output" = --json ]
}

@test "zsh: o arquivo de autocompletar não tem erro de sintaxe" {
  command -v zsh >/dev/null 2>&1 || skip "zsh não instalado"
  zsh -n "$REPO_ROOT/completions/_gita"
}

@test "fish: o arquivo de autocompletar não tem erro de sintaxe" {
  command -v fish >/dev/null 2>&1 || skip "fish não instalado"
  fish --no-execute "$REPO_ROOT/completions/gita.fish"
}
