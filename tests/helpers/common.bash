# Ambiente isolado para cada teste: HOME temporário (com espaço e acento),
# gh falso, nenhuma configuração real do usuário e nenhuma rede.

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
GITA="$REPO_ROOT/bin/gita"

common_setup() {
  mkdir -p "$BATS_TEST_TMPDIR/casa ç/joão"
  # Caminho físico: no macOS, /var é um link para /private/var.
  HOME="$(cd "$BATS_TEST_TMPDIR/casa ç/joão" && pwd -P)"
  export HOME
  unset XDG_CONFIG_HOME XDG_DATA_HOME GITA_ACCOUNT GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN
  unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
  unset GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_DIR GIT_WORK_TREE
  unset GIT_SSH GIT_SSH_COMMAND GIT_ASKPASS SSH_ASKPASS
  export GIT_CONFIG_NOSYSTEM=1
  export GIT_TERMINAL_PROMPT=0
  export NO_COLOR=1
  export GH_CONFIG_DIR="$HOME/.config/gh"
  mkdir -p "$GH_CONFIG_DIR"
  export PATH="$REPO_ROOT/tests/helpers/bin:$REPO_ROOT/bin:$PATH"
  cd "$HOME" || return 1
}

# fake_gh_login HOST LOGIN ID  -> loga uma conta no gh falso (a última fica ativa)
fake_gh_login() {
  local host=$1 login=$2 id=$3
  mkdir -p "$GH_CONFIG_DIR/tokens/$host" "$GH_CONFIG_DIR/ids/$host"
  printf 'tok_SEGREDO_%s_%s' "$login" "$id" > "$GH_CONFIG_DIR/tokens/$host/$login"
  printf '%s' "$id" > "$GH_CONFIG_DIR/ids/$host/$login"
  local f="$GH_CONFIG_DIR/hosts.yml" h u
  : > "$f.tmp"
  for h in "$GH_CONFIG_DIR"/tokens/*; do
    h=${h##*/}
    printf '%s:\n    users:\n' "$h" >> "$f.tmp"
    for u in "$GH_CONFIG_DIR/tokens/$h"/*; do printf '        %s:\n' "${u##*/}" >> "$f.tmp"; done
    printf '    git_protocol: https\n' >> "$f.tmp"
    if [ "$h" = "$host" ]; then
      printf '    user: %s\n' "$login" >> "$f.tmp"
    else
      printf '    user: %s\n' "$(awk -v h="$h" '/^[^ ]/{c=$0;sub(/:$/,"",c)} c==h && /^    user:/{print $2}' "$f" 2>/dev/null)" >> "$f.tmp"
    fi
  done
  mv "$f.tmp" "$f"
}

# ssh_key ARQUIVO LOGIN -> chave falsa que o ssh falso reconhece como LOGIN
ssh_key() {
  mkdir -p "$(dirname "$1")"
  printf 'LOGIN=%s\n' "$2" > "$1"
  chmod 600 "$1"
}

token_of() { cat "$GH_CONFIG_DIR/tokens/${2:-github.com}/$1"; }

# Duas contas logadas e cadastradas: pessoal (global) e trabalho.
two_accounts() {
  fake_gh_login github.com joao-pessoal 111
  fake_gh_login github.com joao-empresa 222
  "$GITA" add pessoal --login joao-pessoal --name "João Pessoal" --email joao@pessoal.dev
  "$GITA" add trabalho --login joao-empresa --name "João Empresa" --email joao@empresa.com
}

# new_repo CAMINHO -> cria um repositório com um commit inicial
new_repo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main
  git -C "$1" remote add origin https://github.com/exemplo/repo.git
}

commit_in() {
  local dir=$1 msg=${2:-alteração}
  printf '%s\n' "$msg $RANDOM" >> "$dir/arquivo.txt"
  git -C "$dir" add arquivo.txt
  git -C "$dir" commit -q -m "$msg"
}

author_of_head() { git -C "$1" log -1 --format='%an <%ae>'; }

cred_fill() {
  local dir=$1 host=${2:-github.com}
  (cd "$dir" && printf 'protocol=https\nhost=%s\n\n' "$host" | git credential fill)
}

# Retrato de todos os arquivos do HOME (caminho + hash), para comparar.
snapshot_home() {
  (cd "$HOME" && find . -type f ! -path './.config/gh/calls.log' -print0 | sort -z | xargs -0 cksum)
}
