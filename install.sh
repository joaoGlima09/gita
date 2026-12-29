#!/usr/bin/env bash
# Instalador do gita (Git Manager Accounts).
#
#   curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
#
# Variáveis:
#   GITA_VERSION      versão a instalar (ex.: v0.4.0). Padrão: a última release.
#   GITA_INSTALL_DIR  pasta do executável. Padrão: ~/.local/bin
#   GITA_NO_COMPLETIONS=1  não instala o autocompletar
#
# Todo o código fica dentro de main(), chamada na última linha: um download
# interrompido não executa nada pela metade. Não faz perguntas (com curl | bash,
# o stdin é o próprio script).

main() {
  set -u
  local repo="joaoGlima09/gita"
  local dest_dir="${GITA_INSTALL_DIR:-$HOME/.local/bin}"
  local dest="$dest_dir/gita"
  local data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
  local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  local src_dir='' tmp=''

  say()  { printf '%s\n' "$*" >&2; }
  fail() { printf 'gita-install: erro: %s\n' "$*" >&2; [ -n "$tmp" ] && rm -rf "$tmp"; exit 1; }

  sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
      sha256sum "$1" | awk '{print $1}'
    else
      shasum -a 256 "$1" | awk '{print $1}'
    fi
  }

  # Copia para o destino gravando ao lado e renomeando: nunca deixa arquivo pela metade.
  put() {
    local from=$1 to=$2 mode=$3
    mkdir -p "$(dirname "$to")" || return 1
    if ! { cp "$from" "$to.tmp.$$" && chmod "$mode" "$to.tmp.$$" && mv -f "$to.tmp.$$" "$to"; }; then
      rm -f "$to.tmp.$$"
      return 1
    fi
  }

  # Executado de dentro do clone: instala os arquivos locais.
  if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    src_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    [ -f "$src_dir/bin/gita" ] || src_dir=''
  fi

  local other
  other=$(command -v gita 2>/dev/null || true)
  if [ -n "$other" ] && [ "$other" != "$dest" ]; then
    say "⚠ já existe outro gita no PATH: $other"
    say "  Ele pode ser outra ferramenta com o mesmo nome. O novo será instalado em $dest."
  fi

  tmp=$(mktemp -d 2>/dev/null || mktemp -d -t gita) || fail "não foi possível criar pasta temporária"
  local comps="gita.bash _gita gita.fish" f

  if [ -n "$src_dir" ]; then
    say "Instalando a partir do clone: $src_dir"
    cp "$src_dir/bin/gita" "$tmp/gita" || fail "não foi possível copiar $src_dir/bin/gita"
    for f in $comps; do
      [ -f "$src_dir/completions/$f" ] && cp "$src_dir/completions/$f" "$tmp/$f"
    done
  else
    command -v curl >/dev/null 2>&1 || fail "curl não encontrado"
    local base
    if [ -n "${GITA_BASE_URL:-}" ]; then
      base=$GITA_BASE_URL   # só para testes
    elif [ -n "${GITA_VERSION:-}" ]; then
      base="https://github.com/$repo/releases/download/$GITA_VERSION"
    else
      base="https://github.com/$repo/releases/latest/download"
    fi
    curl -fsSL "$base/SHA256SUMS" -o "$tmp/SHA256SUMS" || fail "falha ao baixar $base/SHA256SUMS"
    local names="gita"
    [ "${GITA_NO_COMPLETIONS:-}" = 1 ] || names="gita $comps"
    local want got
    for f in $names; do
      want=$(awk -v n="$f" '$2==n || $2=="*"n {print $1}' "$tmp/SHA256SUMS")
      if [ -z "$want" ]; then
        [ "$f" = gita ] && fail "SHA256SUMS não tem a linha do gita"
        continue
      fi
      if ! curl -fsSL "$base/$f" -o "$tmp/$f"; then
        [ "$f" = gita ] && fail "falha ao baixar $base/gita"
        say "⚠ não foi possível baixar $f; o autocompletar fica de fora"
        rm -f "$tmp/$f"
        continue
      fi
      got=$(sha256_of "$tmp/$f")
      [ "$want" = "$got" ] || fail "hash de $f não confere (esperado $want, obtido $got). Nada foi instalado."
    done
  fi

  head -n 1 "$tmp/gita" | grep -q bash || fail "o arquivo baixado não parece o gita"
  put "$tmp/gita" "$dest" 755 || fail "não foi possível gravar $dest"
  say "✓ $("$dest" --version) instalado em $dest"

  if [ "${GITA_NO_COMPLETIONS:-}" != 1 ]; then
    local done_comp=''
    if [ -f "$tmp/gita.bash" ] && put "$tmp/gita.bash" "$data_home/bash-completion/completions/gita" 644; then
      done_comp="$done_comp bash"
    fi
    if [ -f "$tmp/gita.fish" ] && put "$tmp/gita.fish" "$config_home/fish/completions/gita.fish" 644; then
      done_comp="$done_comp fish"
    fi
    if [ -f "$tmp/_gita" ] && put "$tmp/_gita" "$data_home/zsh/site-functions/_gita" 644; then
      done_comp="$done_comp zsh"
    fi
    if [ -n "$done_comp" ]; then
      say "✓ autocompletar instalado para:$done_comp"
      case "${SHELL:-}" in
        */zsh)
          say "  No zsh, garanta no ~/.zshrc, antes do compinit:"
          say "    fpath=(\"$data_home/zsh/site-functions\" \$fpath)" ;;
      esac
    fi
  fi
  rm -rf "$tmp"

  case ":$PATH:" in
    *":$dest_dir:"*) ;;
    *)
      say "⚠ $dest_dir não está no PATH. Adicione ao ~/.bashrc (ou ~/.zshrc):"
      say "    export PATH=\"$dest_dir:\$PATH\""
      ;;
  esac
  say "Próximo passo: gita add NOME --login LOGIN --name \"Seu Nome\" --email EMAIL"
}

main "$@"
