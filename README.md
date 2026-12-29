# gita

<img src="docs/logo.png" alt="gita logo" width="320">

[![CI](https://github.com/joaoGlima09/gita/actions/workflows/ci.yml/badge.svg)](https://github.com/joaoGlima09/gita/actions/workflows/ci.yml) [![npm](https://img.shields.io/npm/v/git-manager-accounts)](https://www.npmjs.com/package/git-manager-accounts)

**English** · [Português](README.pt-BR.md)

Switch between GitHub accounts on the same machine with one command, and **never commit or push with the wrong account**, even when the command is run by an AI agent (Claude Code, Codex).

```bash
gita switch work
```

Instead of logging out and back in, `gita` keeps the four things that make up "the current account" in sync: the **commit author** (`user.name` / `user.email`), the **HTTPS credential** used by `git push`, the **SSH key** and the active **`gh`** account. When something doesn't match, it fails with a clear message instead of silently using another account.

> **Status:** version 0.4.0, all four phases of [SPEC.md](SPEC.md) done: HTTPS and SSH accounts, AI agents, diagnostics, releases and shell completions. CI runs every test on Ubuntu and on macOS with the system's Bash 3.2. Available through `curl` and [npm](https://www.npmjs.com/package/git-manager-accounts).

## Contents

- [What it does](#what-it-does)
- [Quick start](#quick-start)
- [How it works](#how-it-works)
- [Installation](#installation)
- [Usage](#usage)
- [Using it with AI agents](#using-it-with-ai-agents)
- [Files](#files)
- [Exit codes](#exit-codes)
- [Limitations](#limitations)
- [Troubleshooting](#troubleshooting)
- [Development](#development)
- [Roadmap](#roadmap)
- [License](#license)

## What it does

| Layer | Controlled by | If it is wrong | `gita` |
|---|---|---|---|
| Commit author | `user.name` / `user.email` | The commit shows up under the other account, with no error | ✓ |
| HTTPS push/pull | git credential helper | 403 or "repository not found" | ✓ |
| `gh` (PRs, issues) | active `gh` account | PR opened by the wrong account | ✓ (global switch) |
| SSH push/pull | key used by `ssh` | 403 or "repository not found" | ✓ |

`gh auth switch` already exists, but it only covers the credential and `gh`, and only globally. `gita` adds the commit author and the SSH key, and lets you **pin an account to a single repository**.

`gita` **does not store tokens**. It asks `gh` for the right account's token at push time (`gh auth token --user LOGIN`), so your accounts stay where they already are: in `gh`, in the system keyring.

## Quick start

Requirements: **git 2.31+** and **GitHub CLI (`gh`) 2.40+**, with every account already logged in:

```bash
gh auth login --hostname github.com --git-protocol https --web   # once per account
gh auth status
```

Install:

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

Register the accounts. The first one becomes the global account:

```bash
gita add personal --login joao-personal --name "João Pedro" --email joao@gmail.com
gita add work     --login joao-company  --name "João Pedro" --email joao@company.com
```

Then:

```bash
gita switch work           # the whole machine now uses work
gita status                # shows the account and the email in use
gita switch personal --local   # pin this repository to personal
```

A step-by-step guide for a first setup on Ubuntu is in [TUTORIAL.md](TUTORIAL.md) (Portuguese).

## How it works

`gita setup` (run automatically by the first `gita add`) adds **one line** at the end of your `~/.gitconfig`, an `include` of a file managed by `gita`:

```ini
# ~/.config/git-manager-accounts/main.gitconfig (generated)
[credential "https://github.com"]
	helper =
	helper = !'/home/you/.config/git-manager-accounts/bin/gita' __credential
[core]
	sshCommand = '/home/you/.config/git-manager-accounts/bin/gita' __ssh
[ssh]
	variant = ssh
[include]
	path = accounts/personal.gitconfig
```

- The empty `helper =` discards earlier helpers (including the one from `gh auth setup-git`), so git asks only `gita` for the password of that host. Other hosts, like `gitlab.com`, keep their own helpers.
- `include.path` points to the global account. `gita switch NAME` changes that line.
- `core.sshCommand` routes SSH through `gita`: for a host that belongs to an account, it runs `ssh -i KEY -o IdentitiesOnly=yes` with the active account's key. Any other host (your servers, `gitlab.com`) goes to plain `ssh`, unchanged.
- `gita switch NAME --local` writes `gita.account`, `user.name` and `user.email` to the repository's `.git/config`. Local wins over global.
- On `git push`, git calls `gita __credential get`. `gita` resolves the account (`GITA_ACCOUNT` → local → global), asks `gh` for that account's token and answers with it. With no account, a different host or no token, it explains why on stderr and tells git to stop (`quit=1`), never falling back to another account.
- git calls a **fixed copy** of `gita` (`~/.config/git-manager-accounts/bin/gita`), so pushes keep working if the installed copy moves (for example, when switching Node versions with `nvm`).

Nothing is exported to your shell: all state lives in git config files, so it works the same from bash, zsh, fish, an IDE or an agent that opens a new shell for each command.

## Installation

### curl (recommended)

```bash
curl -fsSL https://raw.githubusercontent.com/joaoGlima09/gita/main/install.sh | bash
```

- Downloads `gita`, the shell completions and `SHA256SUMS` from the [latest release](https://github.com/joaoGlima09/gita/releases/latest), checks every hash and installs to `~/.local/bin`, without sudo. If a hash doesn't match, nothing is installed.
- `GITA_VERSION=v0.4.1` pins a version. `GITA_INSTALL_DIR` changes the folder. `GITA_NO_COMPLETIONS=1` skips the completions.
- The script only runs once it has been downloaded in full, and never asks questions.
- If `~/.local/bin` is not in your `PATH`, it prints the line to add.

### npm

```bash
npm install -g git-manager-accounts
```

The package only ships the Bash script and the completions: no dependencies and no `postinstall`. The command is still `gita`, and git always calls a fixed copy, so switching Node versions with `nvm` doesn't break your pushes.

### From the clone

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita && ./install.sh
```

### Shell completions

`install.sh` installs them for bash (`~/.local/share/bash-completion/completions/gita`), fish (`~/.config/fish/completions/gita.fish`) and zsh (`~/.local/share/zsh/site-functions/_gita`). They complete commands, flags and **your account names**. In zsh, add this to `~/.zshrc`, before `compinit`:

```zsh
fpath=(~/.local/share/zsh/site-functions $fpath)
```

> **Name clash:** there is another tool called `gita` (it uses `~/.config/gita/`). This one keeps its files in `~/.config/git-manager-accounts/` and the installer warns if another `gita` is in your `PATH`.

## Usage

| I want to | Command |
|---|---|
| Switch the machine's account | `gita switch work` |
| Pin the account to this repository | `gita switch work --local` |
| Unpin | `gita switch --local --clear` |
| See the account in use | `gita status` |
| List the accounts | `gita list` |
| Use an account for one command only | `gita exec work -- git push` |
| Add an SSH key to an account | `gita add work --ssh-key ~/.ssh/id_work` |
| Check everything (with network) | `gita doctor` |
| Remove an account from `gita` | `gita remove work` |
| Remove `gita` from git's config | `gita uninstall` |
| Register or update an account | `gita add NAME --login L --name N --email E` |

### `gita add NAME`

```
gita add NAME [--login L] [--email E] [--name N] [--host H] [--ssh-key PATH] [--signing-key K]
```

- In an interactive terminal, asks for what is missing and lists the accounts logged in to `gh`. Without a terminal, exits with 2 and names the missing flag.
- If the login is not in `gh`, tells you to run `gh auth login`. `gita` never asks for a password or token.
- Without `--email`, suggests GitHub's private address (`ID+LOGIN@users.noreply.github.com`).
- `--ssh-key` takes the **private** key (`~/.ssh/id_work`, not the `.pub`). Needed only for SSH remotes (`git@github.com:...`).
- `--host` supports GitHub Enterprise Server. `--signing-key` enables signed commits for that account.
- On an existing account, only what you pass changes: `gita add work --ssh-key ~/.ssh/id_work` keeps the login, name and email. `--ssh-key ''` removes the key.

### `gita switch NAME`

- No flag (or `--global`): switches the whole machine and the active `gh` account, from inside or outside a repository.
- `--local`: pins the account to the current repository only.
- Always says the scope:

```
✓ work (joao-company, joao@company.com) is now the global account
✓ work (joao-company, joao@company.com) pinned in ~/dev/api
```

- A global switch inside a repository pinned to another account is applied, but `gita` warns that **this repository did not change** and exits with 6.
- After writing, `gita` reads the effective config back. If something else wins (a `user.email` added to `~/.gitconfig` after the include, a `GIT_AUTHOR_EMAIL` variable), it names the file or variable and exits with 6.

### `gita status`

```
conta:   work (joao-company @ github.com)
escopo:  local  (.git/config)
autor:   João Pedro <joao@company.com>
gh:      joao-personal
✓ tudo coerente
```

Doesn't use the network. Exits with 0 when everything matches and 6 when it finds a mismatch, with the command that fixes each one. `gita status --json` and `gita list --json` print one line of JSON to stdout:

```json
{"schema":1,"account":"work","login":"joao-company","host":"github.com","scope":"local","origin":".git/config","name":"João Pedro","email":"joao@company.com","gh":"joao-company","ok":true,"problems":[]}
```

### `gita exec NAME -- COMMAND`

```
gita exec NAME [--with-token] -- COMMAND [ARGS...]
```

Runs a single command with the account, **without writing anything to disk**:

```bash
gita exec work -- git commit -m "fix: login"
gita exec work -- git push
gita exec work -- gh pr create --fill
```

- Sets the author, the credential helper and `gita.account` through `GIT_CONFIG_COUNT`, which wins over every config file, including a local `credential.helper` and a read-only `.git/config`. An existing `GIT_CONFIG_COUNT` is kept.
- Removes `GIT_AUTHOR_*`, `GIT_COMMITTER_*`, `GH_TOKEN` and `GITHUB_TOKEN` from the environment.
- Sets `GH_TOKEN` **only** when the command is `gh` or with `--with-token`, so the token doesn't leak to any script.
- Ends with `exec`: arguments, stdin, stdout and exit code are preserved. If `gita` itself fails before running the command, it exits with 125.
- Also sets `core.sshCommand`, so SSH remotes use that account's key.

### `gita doctor [NAME]`

Full diagnosis, with network, of the active account (or `NAME`). One ✓ or ✗ per item, and the fix for each ✗:

```
✓ git 2.43.0
✓ gh 2.45.0
✓ ~/.gitconfig inclui ~/.config/git-manager-accounts/main.gitconfig
✓ conta: work (joao-company @ github.com), escopo local (.git/config)
✓ git credential devolve joao-company para https://github.com
✓ token válido: gh api user responde joao-company
✗ a chave SSH autentica como joao-personal, não joao-company
    correção: adicione ~/.ssh/id_work.pub em https://github.com/settings/keys logado como joao-company
```

It checks the git and `gh` versions, the include and the fixed copy, environment variables that override the config, **which helper git really uses** (a `credential.helper` in `.git/config` can get in front of `gita`), that the token answers as the expected login, the SSH key with `ssh -T` (comparing the login in "Hi LOGIN!"), remotes using SSH aliases (`git@github-work:...`, which `gita` doesn't control) and other `gita` programs in your `PATH`. Exits with 0 when everything is ✓ and 6 otherwise.

### `gita remove NAME` and `gita uninstall`

- `remove` deletes only the account's entry in `gita` (it stays logged in to `gh`) and refuses the global account in use.
- `uninstall` removes the include from `~/.gitconfig` and `gita`'s files, keeping the backups. Repositories pinned with `--local` keep their local `user.*`.
- Both ask for confirmation; without a terminal, they require `--yes`.

> The tool's messages are in Portuguese for now.

## Using it with AI agents

`gita` was designed to be called by agents: no command waits for input when stdin is not a terminal, data goes to stdout and warnings to stderr, and every error ends with the command that fixes it.

Run `gita help agents` and paste the output into your project's `AGENTS.md` or `CLAUDE.md`:

```markdown
## Contas do GitHub
Esta máquina tem mais de uma conta, gerenciadas pelo `gita`.
- Antes do primeiro commit, rode `gita status --json` e confira `account` e `email`.
- Se eu pedir uma conta específica, use `gita exec CONTA -- git commit ...` e o mesmo para `git push` e `gh`.
- Não rode `git config user.*` nem `gh auth switch`.
- `gita switch CONTA` muda a máquina toda: só rode se eu pedir para trocar de conta. Para fixar um repositório, use `gita switch CONTA --local`.
- Se o `gita` falhar, pare e me avise. Não tente outra conta.
```

Then just ask: *"commit with the work account"*. The agent runs `gita exec work -- git commit -m "..."`, which uses the account for that command only, without switching yours.

**Sandboxes:**

- **Claude Code** with the sandbox on: writing to `.git/config` may fail and `~/.ssh` is hidden. Prefer `gita exec` with HTTPS remotes. If `gh auth token` can't reach the keyring inside the sandbox, run the push outside it.
- **Codex** in the default `workspace-write` mode: `.git` is read-only and the network is off. Commits and pushes have to leave the sandbox with any tool; `gita` doesn't work around that.

## Files

```
~/.config/git-manager-accounts/     (mode 700)
├── main.gitconfig              included by ~/.gitconfig
├── bin/gita                    fixed copy called by git
├── accounts/
│   ├── personal.gitconfig
│   └── work.gitconfig
└── backup/                     copy of ~/.gitconfig before the setup
```

All files are plain git config files. No tokens are written anywhere.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Success |
| 1 | Unexpected error |
| 2 | Wrong usage |
| 3 | Account does not exist |
| 4 | No credential, or missing/old dependency |
| 5 | Not inside a repository |
| 6 | Diverging configuration |
| 7 | No write permission |
| 125 | `gita exec` failed before running the command (otherwise it returns the command's code) |

## Limitations

- SSH aliases from `~/.ssh/config` (`git@github-work:...`) are not controlled by `gita`: use `git@github.com:...` and let `gita` pick the key. `gita doctor` warns about them.
- With several keys in `ssh-agent`, a key listed for the host in `~/.ssh/config` may still be offered. Not yet verified with real keys.
- GitHub and GitHub Enterprise Server only (no GitLab or Bitbucket).
- Doesn't rewrite the author of existing commits. For the last commit not yet pushed: `git commit --amend --reset-author --no-edit`.
- git drops `GIT_CONFIG_COUNT` when entering submodules. To commit in one with `exec`, run `gita exec` inside it.

## Troubleshooting

- **"Repository not found" or 403 on push:** it's almost always the wrong account. Run `gita status`.
- **I switched, but the project still uses the other account:** it is pinned. Run `gita switch NAME --local` or `gita switch --local --clear`.
- **The commit came out with the wrong author:** switch the account and run `git commit --amend --reset-author --no-edit` (fixes only the last commit).
- **The push asks for a username and password:** check that the remote is HTTPS (`git remote -v`) and that the account is logged in (`gh auth status`).
- **Something else is wrong:** run `gita doctor`. It shows the fix for each problem.
- **Undo everything:** `gita uninstall`. The original `~/.gitconfig` is kept in `~/.config/git-manager-accounts/backup/`.

## Development

### From the source

```bash
git clone https://github.com/joaoGlima09/gita.git && cd gita
```

Tests use [bats-core](https://github.com/bats-core/bats-core) and [ShellCheck](https://www.shellcheck.net/):

```bash
shellcheck bin/gita install.sh scripts/dist.sh tests/helpers/bin/gh tests/helpers/bin/ssh
shellcheck -s bash tests/helpers/common.bash completions/gita.bash
bats tests/
```

Each test runs with a temporary `HOME` (with a space and an accent in the path), its own `GH_CONFIG_DIR` and fake `gh` and `ssh`. **No test touches your real configuration or the network.**

### Project structure

```
bin/gita                single executable (Bash 3.2 compatible)
completions/            bash, zsh and fish completions
install.sh              installer used by curl
scripts/dist.sh         builds the release files and SHA256SUMS
package.json            npm package (distribution only)
.github/workflows/      CI (Ubuntu and macOS) and release
tests/*.bats            tests
AGENTS.md               instructions for AI agents working on this repository
tests/helpers/          fake gh and ssh, shared setup
SPEC.md                 specification and phases
TUTORIAL.md             first use on Ubuntu (Portuguese)
```

### Releasing

1. Update `GITA_VERSION` in `bin/gita` and `version` in `package.json` (a test checks they match).
2. Commit, then tag and push: `git tag v0.5.0 && git push origin v0.5.0`.
3. The release workflow runs the tests, builds the files with `scripts/dist.sh` and publishes the GitHub release with `SHA256SUMS`. The `curl` installer picks it up right away.
4. npm: `npm publish` from a clean clone of the tag, with `--otp=CODE` from the 2FA app. If the account uses staged publishing, approve the version on npmjs.com afterwards.

### Contributing

Read [SPEC.md](SPEC.md) first: it holds the design decisions and the scenarios each phase must pass. Commits follow [Conventional Commits](https://www.conventionalcommits.org/). Keep `bin/gita` a single file compatible with Bash 3.2 (no associative arrays, `mapfile` or `${x,,}`), and run `shellcheck` and `bats` before opening a PR.

## Roadmap

- [x] **Phase 1:** HTTPS accounts: `setup`, `add`, `list`, `switch` (global and per repository), `status`, credential helper, `install.sh`
- [x] **Phase 2:** agents: `gita exec`, `--json`, `gita help agents`
- [x] **Phase 3:** SSH and diagnostics: SSH keys per account, `doctor`, `remove`, `uninstall`
- [x] **Phase 4:** distribution: GitHub releases with `SHA256SUMS`, shell completions, CI on Ubuntu and macOS
- [x] npm package: [`git-manager-accounts`](https://www.npmjs.com/package/git-manager-accounts)
- [ ] Later: per-folder rules (`includeIf`), `gita clone ACCOUNT URL`, `pre-push` hook, Homebrew and `.deb`

## License

[MIT](LICENSE) © joaoGlima09
