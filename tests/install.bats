#!/usr/bin/env bats
# Fase 1: install.sh e pacote npm (cenário 17).

load helpers/common

setup() { common_setup; }

@test "install.sh dentro do clone instala o bin/gita local" {
  export GITA_INSTALL_DIR="$HOME/.local/bin"
  run bash "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  cmp "$REPO_ROOT/bin/gita" "$HOME/.local/bin/gita"
  [[ "$output" == *"não está no PATH"* ]]
}

@test "install.sh cortado no meio não instala nada (cenário 17)" {
  export GITA_INSTALL_DIR="$HOME/.local/bin"
  total=$(wc -l < "$REPO_ROOT/install.sh")
  for n in 10 30 $((total / 2)) $((total - 1)); do
    head -n "$n" "$REPO_ROOT/install.sh" > "$BATS_TEST_TMPDIR/cortado.sh"
    run bash < "$BATS_TEST_TMPDIR/cortado.sh"
    [ ! -e "$HOME/.local/bin/gita" ]
  done
}

@test "instalar pelo npm pack, apagar o prefixo e o push continua funcionando (cenário 17)" {
  command -v npm >/dev/null 2>&1 || skip "npm não disponível"
  fake_gh_login github.com joao-pessoal 111
  export npm_config_cache="$BATS_TEST_TMPDIR/npm-cache"
  export npm_config_update_notifier=false npm_config_fund=false npm_config_audit=false
  (cd "$REPO_ROOT" && npm pack --silent --pack-destination "$BATS_TEST_TMPDIR") > /dev/null
  tgz=$(ls "$BATS_TEST_TMPDIR"/git-manager-accounts-*.tgz)
  # o pacote leva só bin/ (e completions/, quando existir)
  run tar -tzf "$tgz"
  [[ "$output" == *"package/bin/gita"* ]]
  [[ "$output" != *"tests/"* ]]
  [[ "$output" != *"install.sh"* ]]

  prefix="$BATS_TEST_TMPDIR/prefixo npm"
  npm install --silent --offline -g --prefix "$prefix" "$tgz" > /dev/null
  [ -x "$prefix/bin/gita" ]
  "$prefix/bin/gita" add pessoal --login joao-pessoal --name P --email p@x.com
  rm -rf "$prefix"

  new_repo "$HOME/r"
  run cred_fill "$HOME/r"
  [ "$status" -eq 0 ]
  [[ "$output" == *"username=joao-pessoal"* ]]
}

@test "install.sh pela release: confere o hash e instala o gita e o autocompletar" {
  dist=$("$REPO_ROOT/scripts/dist.sh" "$BATS_TEST_TMPDIR/dist")
  export GITA_INSTALL_DIR="$HOME/.local/bin" GITA_BASE_URL="file://$dist"
  run bash < "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  cmp "$REPO_ROOT/bin/gita" "$HOME/.local/bin/gita"
  cmp "$REPO_ROOT/completions/gita.bash" "$HOME/.local/share/bash-completion/completions/gita"
  cmp "$REPO_ROOT/completions/gita.fish" "$HOME/.config/fish/completions/gita.fish"
  cmp "$REPO_ROOT/completions/_gita" "$HOME/.local/share/zsh/site-functions/_gita"
  [[ "$output" == *"autocompletar instalado para: bash fish zsh"* ]]
}

@test "install.sh pela release com hash adulterado não instala nada" {
  dist=$("$REPO_ROOT/scripts/dist.sh" "$BATS_TEST_TMPDIR/dist")
  printf '\n# alterado\n' >> "$dist/gita"
  export GITA_INSTALL_DIR="$HOME/.local/bin" GITA_BASE_URL="file://$dist"
  run bash < "$REPO_ROOT/install.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"hash de gita não confere"* ]]
  [ ! -e "$HOME/.local/bin/gita" ]
  [ ! -e "$HOME/.local/share/bash-completion" ]
}

@test "install.sh com GITA_NO_COMPLETIONS=1 instala só o executável" {
  dist=$("$REPO_ROOT/scripts/dist.sh" "$BATS_TEST_TMPDIR/dist")
  export GITA_INSTALL_DIR="$HOME/.local/bin" GITA_BASE_URL="file://$dist" GITA_NO_COMPLETIONS=1
  run bash < "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  [ -x "$HOME/.local/bin/gita" ]
  [ ! -e "$HOME/.local/share/bash-completion" ]
}

@test "SHA256SUMS da release lista os quatro arquivos" {
  dist=$("$REPO_ROOT/scripts/dist.sh" "$BATS_TEST_TMPDIR/dist")
  run awk '{print $2}' "$dist/SHA256SUMS"
  [ "$output" = $'gita\ngita.bash\n_gita\ngita.fish' ]
}

@test "versão do package.json bate com a do gita" {
  v=$("$GITA" --version)
  grep -q "\"version\": \"${v#gita }\"" "$REPO_ROOT/package.json"
}
