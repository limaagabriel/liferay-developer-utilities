# lp — Liferay Portal CLI Tools

`lp` is a collection of Bash-based CLI tools designed to streamline Liferay Portal development workflows. It simplifies managing Git worktrees, server bundles, and local environment components like MySQL.

## Key Features

-   **Development Sessions**: The "bread and butter" of `lp`. It uses `tmux` (or `zellij`) to orchestrate a unified development environment (bundle logs, git, and workspace shell) in a single terminal.
-   **Git Worktree Management**: Quickly add, switch, and remove branch-specific worktrees.
-   **Server Bundles**: Automated bundle management tied to your active worktree.
-   **MySQL Support**: Easily start and reset the `lportal` database.
-   **Playwright Utilities**: Streamlined execution of portal tests.
-   **Fuzzy Search**: Rapidly find and navigate to modules using `lp portal cdm` (requires `fzf`).
-   **Tab Completion**: Seamless branch name auto-completion for all relevant commands.

## Quick Start (Automated Installation)

The easiest way to get started is to use the provided automated installation command:

```bash
# Download and install
curl -sSL https://raw.githubusercontent.com/limaagabriel/liferay-developer-utilities/main/install.sh | bash

# Refresh your shell
source ~/.zshrc  # or ~/.bashrc

# Initialize configuration
lp config init
```

## Manual Installation

1.  Clone this repository to a directory of your choice (e.g., `~/.local/share/lp`):
    ```bash
    git clone https://github.com/limaagabriel/liferay-developer-utilities.git ~/.local/share/lp
    ```
2.  Source `lp.sh` in your shell profile (`~/.zshrc` or `~/.bashrc`):
    ```bash
    source ~/.local/share/lp/lp.sh
    ```
3.  Restart your terminal or source your profile.
4.  Run `lp config init` to set up your environment (paths, repository names, etc.).

## Core Commands

### Development Sessions
Orchestrate your workflow with `tmux` (the default) or `zellij`. These commands are the primary way to develop on Liferay Portal.
```bash
lp session start my-feature  # Start a session with workspace shell, bundle, and git
lp session enter my-feature  # Re-attach to an existing session
lp session exit (or detach)    # Detach from the session
lp session stop my-feature   # Kill the session and stop the portal
```

Pick the multiplexer with `SESSION_BACKEND=zellij` in `~/.config/lp/config`, or per command with `--backend zellij`. `describe`, `status`, `update`, `add`, `restart`, `rebuild` and `start -d/-s` work on tmux only.

### Git Worktrees
Manage your portal development branches without constant `git checkout` switching.
```bash
lp worktree add my-feature    # Adds a new worktree and bundle
lp worktree cd my-feature     # Jump to the worktree directory
lp bundle build my-feature    # Build the portal bundle
lp bundle start my-feature    # Start the Liferay server
```

### Server Bundles
Manage Liferay server bundles independently.
```bash
lp bundle cd my-feature       # Jump to the tomcat/bin directory
lp bundle remove my-feature   # Delete a specific bundle
lp bundle reset my-feature    # Reset the bundle database and caches
```

### Local Environment
Quickly manage your local development database and cleaning tasks.
```bash
lp mysql start             # Start MySQL container and initialize database
lp mysql reset             # Reset (drop/recreate) the lportal database
```

### Git Utilities
```bash
lp git patch https://.../fix.patch  # Apply a remote patch to the current repo
```

### Navigation & Shortcuts
```bash
lp portal cdm     # Fuzzy search modules and jump to them (cd + fzf)
lp portal gw ...  # Run gradle tasks from any directory within a worktree
```

### Scripting and Agents
`bin/lp-query` is a read-only, banner-free entry point for scripts and agents. It works without the `lp` shell function, so it never resolves to CUPS `lp`. It runs only the commands listed in `_LP_QUERY_CMDS` (`lib/init.sh`) and exits 2 for any other command.
```bash
~/dev/scripts/bin/lp-query worktree path my-feature  # Print the worktree path
~/dev/scripts/bin/lp-query bundle status my-feature  # Print KEY=value bundle facts
```

## Configuration

Your configuration is stored in `~/.config/lp/config`. You can view your current resolved configuration by running:

```bash
lp config
```

To re-run the interactive setup:
```bash
lp config init
```

`CONTAINER_ENGINE` chooses what runs the MySQL and PostgreSQL servers: `docker`, `podman` or `auto` (the default: Docker when it is installed, otherwise Podman). Each engine keeps its own containers and databases, so switching engines does not move your data. `lp` never falls back to the other engine when the configured one is missing. Inside a toolbox, `lp` runs the host's Podman, so the containers live on the host: run `podman logs mysql` there. On a machine with both engines, set `CONTAINER_ENGINE` explicitly, because `auto` can choose differently on the host and in a toolbox.

## Shortcuts (Aliases)

If enabled during configuration (default: `yes`), `lp` provides several convenient aliases:
-   `cdm`: Short for `lp portal cdm`.
-   `gw`: Short for `lp portal gw`.
-   `lp_branch_vars`: Sets `WORKTREE_DIR` and `BUNDLE_DIR` for the current shell session.

## Compatibility

-   **Bash**: 3.2+
-   **Zsh**: Supported
-   **OS**: Linux, macOS (untested but should work)

---
*Developed for Liferay Portal Engineers.*
