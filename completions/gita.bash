# Autocompletar do gita para bash.
# Instalação: copie para ~/.local/share/bash-completion/completions/gita
# (o install.sh já faz isso) ou rode: source completions/gita.bash

_gita_accounts() {
  local d="${XDG_CONFIG_HOME:-$HOME/.config}/git-manager-accounts/accounts" f
  for f in "$d"/*.gitconfig; do
    [ -e "$f" ] || continue
    f=${f##*/}
    printf '%s\n' "${f%.gitconfig}"
  done
}

_gita() {
  local cur prev cmd words i seen_dd=0
  cur=${COMP_WORDS[COMP_CWORD]}
  prev=${COMP_WORDS[COMP_CWORD-1]:-}
  cmd=${COMP_WORDS[1]:-}
  COMPREPLY=()

  if [ "$COMP_CWORD" -eq 1 ]; then
    words="add switch exec status list doctor remove setup uninstall help --version --help"
    # shellcheck disable=SC2207
    COMPREPLY=($(compgen -W "$words" -- "$cur"))
    return 0
  fi

  case "$cmd" in
    switch)
      words="--global --local --clear $(_gita_accounts)" ;;
    exec)
      for ((i = 2; i < COMP_CWORD; i++)); do
        [ "${COMP_WORDS[i]}" = "--" ] && seen_dd=1
      done
      if [ "$seen_dd" = 1 ]; then
        if [ "$prev" = "--" ]; then
          # shellcheck disable=SC2207
          COMPREPLY=($(compgen -c -- "$cur"))
        fi
        return 0
      fi
      words="--with-token -- $(_gita_accounts)" ;;
    add)
      case "$prev" in
        --ssh-key)
          # shellcheck disable=SC2207
          COMPREPLY=($(compgen -f -- "$cur"))
          return 0 ;;
        --login|--email|--name|--host|--signing-key) return 0 ;;
      esac
      words="--login --email --name --host --ssh-key --signing-key" ;;
    status|list) words="--json" ;;
    doctor) words="$(_gita_accounts)" ;;
    remove) words="--yes $(_gita_accounts)" ;;
    uninstall) words="--yes" ;;
    help) words="agents add switch exec" ;;
    *) return 0 ;;
  esac
  # shellcheck disable=SC2207
  COMPREPLY=($(compgen -W "$words" -- "$cur"))
  return 0
}

complete -o default -F _gita gita
