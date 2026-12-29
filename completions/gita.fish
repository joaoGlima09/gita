# Autocompletar do gita para fish.
# Instalação: copie para ~/.config/fish/completions/gita.fish (o install.sh já faz isso).

function __gita_accounts
    set -l d (set -q XDG_CONFIG_HOME; and echo $XDG_CONFIG_HOME; or echo $HOME/.config)/git-manager-accounts/accounts
    for f in $d/*.gitconfig
        basename $f .gitconfig
    end
end

function __gita_exec_has_dd
    contains -- -- (commandline -opc)
end

set -l cmds add switch exec status list doctor remove setup uninstall help

complete -c gita -f
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a add -d 'cadastra ou atualiza uma conta'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a switch -d 'troca a conta'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a exec -d 'usa a conta em um só comando'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a status -d 'mostra a conta em uso'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a list -d 'lista as contas'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a doctor -d 'diagnóstico completo'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a remove -d 'apaga o cadastro de uma conta'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a setup -d 'prepara a configuração do git'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a uninstall -d 'tira o gita da configuração do git'
complete -c gita -n "not __fish_seen_subcommand_from $cmds" -a help -d 'ajuda'

complete -c gita -n '__fish_seen_subcommand_from switch' -l global -d 'troca a máquina toda'
complete -c gita -n '__fish_seen_subcommand_from switch' -l local -d 'fixa no repositório atual'
complete -c gita -n '__fish_seen_subcommand_from switch' -l clear -d 'desafixa o repositório'
complete -c gita -n '__fish_seen_subcommand_from switch doctor remove' -a '(__gita_accounts)'

complete -c gita -n '__fish_seen_subcommand_from exec; and not __gita_exec_has_dd' -a '(__gita_accounts)'
complete -c gita -n '__fish_seen_subcommand_from exec; and not __gita_exec_has_dd' -l with-token -d 'define GH_TOKEN'
complete -c gita -n '__fish_seen_subcommand_from exec; and __gita_exec_has_dd' -F -a '(__fish_complete_subcommand --fcs-skip=2)'

complete -c gita -n '__fish_seen_subcommand_from add' -l login -x -d 'login no GitHub'
complete -c gita -n '__fish_seen_subcommand_from add' -l email -x -d 'e-mail dos commits'
complete -c gita -n '__fish_seen_subcommand_from add' -l name -x -d 'nome do autor'
complete -c gita -n '__fish_seen_subcommand_from add' -l host -x -d 'host do GitHub'
complete -c gita -n '__fish_seen_subcommand_from add' -l ssh-key -r -F -d 'chave SSH privada'
complete -c gita -n '__fish_seen_subcommand_from add' -l signing-key -x -d 'chave de assinatura'

complete -c gita -n '__fish_seen_subcommand_from status list' -l json -d 'saída em JSON'
complete -c gita -n '__fish_seen_subcommand_from remove uninstall' -l yes -d 'não pede confirmação'
complete -c gita -n '__fish_seen_subcommand_from help' -a 'agents add switch exec'
