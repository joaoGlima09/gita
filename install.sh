#!/usr/bin/env bash
# Instalador do gita (Git Manager Accounts).
#
#   curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
#
# Variáveis:
#   GITA_VERSION      versão a instalar (ex.: v0.1.0). Padrão: a última release.
#   GITA_INSTALL_DIR  pasta de destino. Padrão: ~/.local/bin
#
# Todo o código fica dentro de main(), chamada na última linha: um download
# interrompido não executa nada pela metade. Não faz perguntas (com curl | bash,
# o stdin é o próprio script).

main() {
  set -u
  local repo="joaoGlima09/gita"
  local dest_dir="${GITA_INSTALL_DIR:-$HOME/.local/bin}"
  local dest="$dest_dir/gita"
  local src_dir='' tmp='' src

  say()  { printf '%s\n' "$*" >&2; }
  fail() { printf 'gita-install: erro: %s\n' "$*" >&2; [ -n "$tmp" ] && rm -rf "$tmp"; exit 1; }

  # Executado de dentro do clone: instala o bin/gita local.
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

  if [ -n "$src_dir" ]; then
    src="$src_dir/bin/gita"
    cp "$src" "$tmp/gita" || fail "não foi possível copiar $src"
    say "Instalando a partir do clone: $src"
  else
    command -v curl >/dev/null 2>&1 || fail "curl não encontrado"
    local base
    if [ -n "${GITA_VERSION:-}" ]; then
      base="https://github.com/$repo/releases/download/$GITA_VERSION"
    else
      base="https://github.com/$repo/releases/latest/download"
    fi
    curl -fsSL "$base/gita" -o "$tmp/gita" || fail "falha ao baixar $base/gita"
    curl -fsSL "$base/SHA256SUMS" -o "$tmp/SHA256SUMS" || fail "falha ao baixar $base/SHA256SUMS"
    local want got
    want=$(awk '$2=="gita" || $2=="*gita" {print $1}' "$tmp/SHA256SUMS")
    [ -n "$want" ] || fail "SHA256SUMS não tem a linha do gita"
    if command -v sha256sum >/dev/null 2>&1; then
      got=$(sha256sum "$tmp/gita" | awk '{print $1}')
    else
      got=$(shasum -a 256 "$tmp/gita" | awk '{print $1}')
    fi
    [ "$want" = "$got" ] || fail "hash não confere (esperado $want, obtido $got). Nada foi instalado."
  fi

  head -n 1 "$tmp/gita" | grep -q bash || fail "o arquivo baixado não parece o gita"
  mkdir -p "$dest_dir" || fail "não foi possível criar $dest_dir"
  chmod 755 "$tmp/gita"
  # Grava ao lado e renomeia: nunca deixa um gita pela metade no destino.
  if ! { cp "$tmp/gita" "$dest.tmp.$$" && mv -f "$dest.tmp.$$" "$dest"; }; then
    rm -f "$dest.tmp.$$"; fail "não foi possível gravar $dest"
  fi
  rm -rf "$tmp"

  say "✓ $("$dest" --version) instalado em $dest"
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
