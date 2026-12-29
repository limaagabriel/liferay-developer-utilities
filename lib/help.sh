#!/bin/bash
# lib/help.sh — Command registry and help display functions for lp.
#
# MAINTENANCE: When adding a new command, update the following functions:
#   _lp_ns_cmds     — add the command name to its namespace's list
#   _lp_cmd_desc    — add a one-line description
#   _lp_cmd_usage   — add the usage synopsis
#   _lp_cmd_opts    — add the options block
#   _lp_cmd_examples — add at least one example
#
# Uses case statements (no declare -A) for bash 3 / zsh compatibility.

# ---------------------------------------------------------------------------
# Registry — namespace list, command list, and per-command metadata
# ---------------------------------------------------------------------------

# Space-separated list of all namespaces (defines display order)
_LP_NAMESPACES="worktree reference bundle base portal playwright mysql postgresql database session config git self modules"

# _lp_ns_alias <token> — resolve a namespace shorthand to its real name.
# Returns the input unchanged if no alias matches.
_lp_ns_alias() {
    case "$1" in
        w)   echo "worktree" ;;
        ref) echo "reference" ;;
        b)   echo "bundle" ;;
        ba)  echo "base" ;;
        p)   echo "portal" ;;
        pw)  echo "playwright" ;;
        ms)  echo "mysql" ;;
        pg)  echo "postgresql" ;;
        db)  echo "database" ;;
        s)   echo "session" ;;
        c)   echo "config" ;;
        g)   echo "git" ;;
        se)  echo "self" ;;
        m)   echo "modules" ;;
        *)   echo "$1" ;;
    esac
}

# _lp_ns_alias_for <ns> — reverse lookup: shorthand for a real namespace, or empty.
_lp_ns_alias_for() {
    case "$1" in
        worktree)   echo "w" ;;
        reference)  echo "ref" ;;
        bundle)     echo "b" ;;
        base)       echo "ba" ;;
        portal)     echo "p" ;;
        playwright) echo "pw" ;;
        mysql)      echo "ms" ;;
        postgresql) echo "pg" ;;
        database)   echo "db" ;;
        session)    echo "s" ;;
        config)     echo "c" ;;
        git)        echo "g" ;;
        self)       echo "se" ;;
        modules)    echo "m" ;;
        *)          echo "" ;;
    esac
}

# _lp_ns_desc <ns> — one-line description for a namespace
_lp_ns_desc() {
    case "$1" in
        worktree) echo "Manage git worktrees for portal branches" ;;
        reference) echo "Manage the session's reference branch (used as default by other commands)" ;;
        bundle)   echo "Manage Liferay bundle directories" ;;
        base)     echo "Manage reusable base bundles for fast cloning into worktrees" ;;
        portal)   echo "Liferay Portal development utilities" ;;
        playwright) echo "Playwright test utilities" ;;
        mysql)    echo "Manage the MySQL Docker container" ;;
        postgresql) echo "Manage the PostgreSQL Docker container" ;;
        database) echo "Backend-aware database operations (routes to mysql, postgresql, or hypersonic)" ;;
        session)  echo "Manage tmux or zellij development sessions" ;;
        config)   echo "Manage per-user lp configuration" ;;
        git)      echo "Git utilities" ;;
        self)     echo "Maintenance for the lp tool itself" ;;
        modules)  echo "Portal module utilities" ;;
        *)        echo "" ;;
    esac
}

# _lp_ns_cmds <ns> — space-separated command list for a namespace (defines display order)
_lp_ns_cmds() {
    case "$1" in
        worktree) echo "add cd list path remove root" ;;
        reference) echo "get set reset" ;;
        bundle)   echo "build refresh rebase db properties ports start kill reset cd remove info list env status" ;;
        base)     echo "build list info refresh sync remove" ;;
        portal)   echo "buildLang cdm gw sf sample setup" ;;
        playwright) echo "test trace" ;;
        mysql)    echo "reset start stop drop status remove" ;;
        postgresql) echo "reset start stop drop status remove" ;;
        database) echo "status reset drop switch start stop remove" ;;
        session)  echo "list start stop enter exit detach add rebuild restart describe status update" ;;
        config)   echo "show init" ;;
        git)      echo "add-remote remove-remote update-master update-ee patch bisect" ;;
        self)     echo "update" ;;
        modules)  echo "changed deploy" ;;
        *)        echo "" ;;
    esac
}

# _lp_cmd_alias <ns> <cmd> — resolve a command alias to its real name
_lp_cmd_alias() {
    case "$1/$2" in
        session/detach) echo "exit" ;;
        *) echo "$2" ;;
    esac
}

# _lp_cmd_desc <ns> <cmd> — one-line description
_lp_cmd_desc() {
    local cmd
    cmd=$(_lp_cmd_alias "$1" "$2")
    case "$1/$cmd" in
        worktree/add)     echo "Add a new git worktree for a branch" ;;
        worktree/cd)      echo "Change the current directory to a worktree" ;;
        worktree/list)    echo "List all active worktrees and their bundles" ;;
        worktree/path)    echo "Print the directory of a worktree (defaults to the reference branch)" ;;
        worktree/remove)  echo "Remove a worktree, its bundle directory, and any active session" ;;
        worktree/root)    echo "Change the current directory to the root of a worktree" ;;
        reference/get)    echo "Get the current session's reference branch" ;;
        reference/set)    echo "Set the reference branch for the session" ;;
        reference/reset)  echo "Reset the reference branch to master" ;;
        portal/buildLang) echo "Run buildLang task in the portal-language-lang module" ;;
        portal/cdm)       echo "Fuzzy module search and cd in the current git repository" ;;
        portal/gw)        echo "Run gradle tasks in the current directory" ;;
        portal/sf)        echo "Run source formatter for the current branch" ;;
        portal/setup)     echo "Install portal worktree tooling and compile portal (ant setup-profile-dxp + ant compile)" ;;
        playwright/test)  echo "Run Playwright tests in the current worktree" ;;
        playwright/trace) echo "Open a Playwright trace file in the trace viewer" ;;
        bundle/build)     echo "Build the portal bundle from the worktree" ;;
        bundle/refresh)   echo "Refresh portal jars in the active bundle" ;;
        bundle/rebase)    echo "Rebuild a bundle from a different base bundle (destructive)" ;;
        bundle/db)        echo "Control the database backend inside a bundle (hypersonic/mysql/postgresql)" ;;
        bundle/properties) echo "Copy portal-ext.properties and set database to branch name" ;;
        bundle/ports)     echo "Configure port offsets for the bundle and its worktree's test settings" ;;
        bundle/start)     echo "Start the Liferay server for a bundle" ;;
        bundle/kill)      echo "Kill the running bundle process by port" ;;
        bundle/reset)     echo "Reset the bundle database and caches (work, temp, osgi/state)" ;;
        bundle/cd)        echo "Change the current directory to a bundle" ;;
        bundle/remove)    echo "Remove a bundle directory" ;;
        bundle/info)      echo "Show provenance metadata for a worktree's bundle" ;;
        bundle/list)      echo "List all bundles with their offset and key ports" ;;
        bundle/env)       echo "Print export statements for the bundle's ports (eval-able)" ;;
        bundle/status)    echo "Print a bundle's ports, database, built commit and staleness as KEY=value lines" ;;
        base/build)       echo "Snapshot a worktree bundle into a named base" ;;
        base/list)        echo "List all base bundles with size, age, commit, and source branch" ;;
        base/info)        echo "Show provenance metadata for a base" ;;
        base/refresh)     echo "Re-snapshot an existing base (alias for 'build --yes')" ;;
        base/sync)        echo "Re-clone a worktree bundle from its base if drifted" ;;
        base/remove)      echo "Remove a base bundle" ;;
        mysql/reset)      echo "Reset a specific database (drop and recreate)" ;;
        mysql/start)      echo "Start MySQL container and ensure a branch-specific database exists" ;;
        mysql/stop)       echo "Stop the MySQL container (preserving data)" ;;
        mysql/drop)       echo "Drop a specific branch's database" ;;
        mysql/status)     echo "Check MySQL container status and list databases" ;;
        mysql/remove)     echo "Remove the MySQL container + all databases" ;;
        postgresql/reset) echo "Reset a specific database (drop and recreate)" ;;
        postgresql/start) echo "Start PostgreSQL container and ensure a branch-specific database exists" ;;
        postgresql/stop)  echo "Stop the PostgreSQL container (preserving data)" ;;
        postgresql/drop)  echo "Drop a specific branch's database" ;;
        postgresql/status) echo "Check PostgreSQL container status and list databases" ;;
        postgresql/remove) echo "Remove the PostgreSQL container + all databases" ;;
        session/list)     echo "List all active development sessions" ;;
        session/start)    echo "Start a new development session using tmux or zellij" ;;
        session/stop)     echo "Stop a development session and end its tmux or zellij session" ;;
        session/enter)    echo "Enter an existing development session" ;;
        session/exit)     echo "Exit the current session (detach from tmux or zellij)" ;;
        session/add)      echo "Add a new window to the current session" ;;
        session/rebuild)  echo "Rebuild the bundle and restart the server in a session" ;;
        session/restart)  echo "Restart the server in a session" ;;
        session/describe) echo "Set or update the description of a development session" ;;
        session/status)   echo "Set or update the status of a development session (pending, progress, etc.)" ;;
        session/update)   echo "Update the description and/or status of a development session" ;;
        config/show)      echo "Show the currently resolved lp configuration" ;;
        config/init)      echo "Interactively create the per-user config file" ;;
        git/add-remote)   echo "Add a new git remote to the master worktree and fetch all remotes" ;;
        git/remove-remote) echo "Remove a git remote from the master worktree" ;;
        git/update-master) echo "Sync master branch with upstream and origin" ;;
        git/update-ee)    echo "Sync ee branch with upstream and origin" ;;
        git/patch)        echo "Download a git patch from a URL and apply it" ;;
        git/bisect)       echo "Automate the Liferay Portal bisection process" ;;
        self/update)      echo "Update the lp tool from its git repository" ;;
        modules/changed) echo "List all changed modules in the current branch comparing to a base branch" ;;
        modules/deploy)   echo "Run gw deploy in a module or all changed modules" ;;
        database/status)  echo "Show current database backend status (mysql|postgresql only)" ;;
        database/reset)   echo "Reset the database for a branch (routes by backend)" ;;
        database/drop)    echo "Drop the database for a branch (routes by backend)" ;;
        database/switch)  echo "Switch backend (hypersonic|mysql|postgresql) for a branch" ;;
        database/start)   echo "Start the database backend runtime (mysql|postgresql only)" ;;
        database/stop)    echo "Stop the database backend runtime (mysql|postgresql only)" ;;
        database/remove)  echo "Remove the database backend runtime + all DBs (mysql|postgresql only)" ;;
        *)                echo "" ;;
    esac
}

# _lp_cmd_usage <ns> <cmd> — usage synopsis
_lp_cmd_usage() {
    local cmd
    cmd=$(_lp_cmd_alias "$1" "$2")
    case "$1/$cmd" in
        worktree/add)     echo "lp worktree add [options] <branch>" ;;
        worktree/cd)      echo "lp worktree cd <branch>" ;;
        worktree/list)    echo "lp worktree list" ;;
        worktree/path)    echo "lp worktree path [--allow-missing] [branch]" ;;
        worktree/remove)  echo "lp worktree remove [-b] [-y] [-v] [--backend <name>] <branch>..." ;;
        worktree/root)    echo "lp worktree root" ;;
        reference/get)    echo "lp reference get" ;;
        reference/set)    echo "lp reference set [-t|--this] [branch-name]" ;;
        reference/reset)  echo "lp reference reset" ;;
        portal/buildLang) echo "lp portal buildLang [options]" ;;
        portal/cdm)       echo "lp portal cdm" ;;
        portal/gw)
            echo "lp portal gw [options] [tasks...]" ;;
        portal/sf)
            echo "lp portal sf [options]" ;;
        portal/setup)     echo "lp portal setup [-q|-v] [-s] [branch]" ;;
        playwright/test)  echo "lp playwright test [options] <test-name>" ;;
        playwright/trace) echo "lp playwright trace <trace-file>" ;;
        bundle/build)     echo "lp bundle build [options] <branch>" ;;
        bundle/refresh)   echo "lp bundle refresh [-q|-v] [branch]" ;;
        bundle/rebase)    echo "lp bundle rebase [<branch>] --from-base <name> [-y]" ;;
        bundle/db)        echo "lp bundle db [mysql|hypersonic|postgresql] [branch]" ;;
        bundle/properties) echo "lp bundle properties [options] [branch]" ;;
        bundle/ports)     echo "lp bundle ports [-p <offset> | -r] [branch]" ;;
        bundle/start)     echo "lp bundle start [--no-warmup] [-v] [branch]" ;;
        bundle/kill)      echo "lp bundle kill [-y|--yes] [-v] [branch]" ;;
        bundle/reset)     echo "lp bundle reset [-y|--yes] [-v] [branch]" ;;
        bundle/cd)        echo "lp bundle cd <branch>" ;;
        bundle/remove)    echo "lp bundle remove [-v] <branch>" ;;
        bundle/info)      echo "lp bundle info [<branch>]" ;;
        bundle/list)      echo "lp bundle list [--names]" ;;
        bundle/env)       echo "lp bundle env [<branch>]" ;;
        bundle/status)    echo "lp bundle status [<branch>]" ;;
        base/build)       echo "lp base build [-b <branch>] [-y] <name>" ;;
        base/list)        echo "lp base list [--names]" ;;
        base/info)        echo "lp base info <name>" ;;
        base/refresh)     echo "lp base refresh [-b <branch>] <name>" ;;
        base/sync)        echo "lp base sync [-y] [<branch>]" ;;
        base/remove)      echo "lp base remove <name>" ;;
        mysql/reset)      echo "lp mysql reset [-y|--yes] [branch]" ;;
        mysql/start)      echo "lp mysql start [branch]" ;;
        mysql/stop)       echo "lp mysql stop" ;;
        mysql/drop)       echo "lp mysql drop [-y|--yes] [branch]" ;;
        mysql/status)     echo "lp mysql status" ;;
        mysql/remove)     echo "lp mysql remove [-y|--yes]" ;;
        postgresql/reset) echo "lp postgresql reset [-y|--yes] [branch]" ;;
        postgresql/start) echo "lp postgresql start [branch]" ;;
        postgresql/stop)  echo "lp postgresql stop" ;;
        postgresql/drop)  echo "lp postgresql drop [-y|--yes] [branch]" ;;
        postgresql/status) echo "lp postgresql status" ;;
        postgresql/remove) echo "lp postgresql remove [-y|--yes]" ;;
        session/list)     echo "lp session list [--backend <name>]" ;;
        session/start)    echo "lp session start [options] [--backend <name>] [branch]" ;;
        session/stop)     echo "lp session stop [--backend <name>] [branch]" ;;
        session/enter)    echo "lp session enter [--backend <name>] [branch]" ;;
        session/exit)     echo "lp session exit" ;;
        session/add)      echo "lp session add [options] <window-name>" ;;
        session/rebuild)  echo "lp session rebuild" ;;
        session/restart)  echo "lp session restart" ;;
        session/describe) echo "lp session describe [branch] <description>" ;;
        session/status)   echo "lp session status [branch] <status>" ;;
        session/update)   echo "lp session update [branch] [-d description] [-s status]" ;;
        config/show)      echo "lp config" ;;
        config/init)      echo "lp config init" ;;
        git/add-remote)   echo "lp git add-remote [-v] <name> <url>" ;;
        git/remove-remote) echo "lp git remove-remote [-v] <name>" ;;
        git/update-master) echo "lp git update-master [-v]" ;;
        git/update-ee)    echo "lp git update-ee [-v]" ;;
        git/patch)        echo "lp git patch <url>" ;;
        git/bisect)       echo "lp git bisect -g <good> -b <bad> [--backend <name>] [branch]" ;;
        self/update)      echo "lp self update [-v]" ;;
        modules/changed) echo "lp modules changed [options]" ;;
        modules/deploy)   echo "lp modules deploy [options] [module_path...]" ;;
        database/status)  echo "lp database status [branch]" ;;
        database/reset)   echo "lp database reset [-y|--yes] [-v] [branch]" ;;
        database/drop)    echo "lp database drop [-y|--yes] [-v] [branch]" ;;
        database/switch)  echo "lp database switch [mysql|hypersonic|postgresql] [branch]" ;;
        database/start)   echo "lp database start [-v] [branch]" ;;
        database/stop)    echo "lp database stop [branch]" ;;
        database/remove)  echo "lp database remove [-y|--yes] [branch]" ;;
        *)                echo "" ;;
    esac
}

# _lp_cmd_opts <ns> <cmd> — options block (multi-line)
_lp_cmd_opts() {
    local cmd
    cmd=$(_lp_cmd_alias "$1" "$2")
    case "$1/$cmd" in
        worktree/add)
            echo "  -b, --base <branch>     Base branch to create from (defaults to master)"
            echo "  -r, --remote <remote>   Track from a remote branch"
            echo "  -c, --cd                Automatically 'lp worktree cd' after adding"
            echo "  -s, --session           Automatically 'lp session start' after adding (skips build)"
            echo "  -v, --verbose           Show full git output"
            echo "  -h, --help              Show this help"
            ;;
        worktree/cd)
            echo "  -h, --help   Show this help"
            ;;
        worktree/list)
            echo "  -h, --help   Show this help"
            ;;
        worktree/path)
            echo "  --allow-missing   Print the path even if the worktree does not exist yet"
            echo "  -h, --help        Show this help"
            ;;
        worktree/remove)
            echo "  -b, --branch    Also delete the local branch"
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full git output"
            echo "      --backend <name>  Only look for the branch's session on this backend (tmux or zellij)"
            echo "  -h, --help      Show this help"
            echo "  Note: Without --backend, the session is ended on any installed backend."
            ;;
        worktree/root)
            echo "  -h, --help      Show this help"
            ;;
        reference/get)
            echo "  -h, --help      Show this help"
            ;;
        reference/set)
            echo "  -t, --this      Use the current worktree's branch as the reference"
            echo "  -h, --help      Show this help"
            ;;
        reference/reset)
            echo "  -h, --help      Show this help"
            ;;
        portal/buildLang)
            echo "  -q, --quiet     Hide gradle output"
            echo "  -v, --verbose   Show full gradle output (default)"
            echo "  -h, --help      Show this help"
            ;;
        portal/cdm)
            echo "  -h, --help      Show this help"
            echo "  Note: Requires 'fzf' to be installed"
            ;;
        portal/gw)
            echo "  -q, --quiet     Hide gradle output"
            echo "  -v, --verbose   Show full gradle output (default)"
            echo "  -h, --help      Show this help"
            ;;
        portal/sf)
            echo "  -a, --all         Run format-source-all instead of format-source-current-branch"
            echo "  -e, --extension   Filter by file extension (e.g. java, tss, css)"
            echo "  -c, --check       Filter by check name"
            echo "  -q, --quiet       Hide ant output"
            echo "  -v, --verbose     Show full ant output (default)"
            echo "  -h, --help        Show this help"
            ;;
        portal/setup)
            echo "  -s, --snapshots-included  Also run 'ant install-portal-snapshots' to publish the full portal"
            echo "                            SNAPSHOT set (impl, test, web, util-*) to local .m2."
            echo "                            'ant compile' already installs the portal-kernel snapshot."
            echo "  -q, --quiet               Hide ant output"
            echo "  -v, --verbose             Show full ant output (default)"
            echo "  -h, --help                Show this help"
            ;;
        portal/sample)
            echo "  -c, --client-extension [pattern]  Deploy matching client extensions (or list all if no pattern)"
            echo "  -h, --help                        Show this help"
            ;;
        playwright/test)
            echo "  -n <number>     Number of times to run the test (default: 1)"
            echo "  -g <string>     Filter to only run tests with a title matching the given string"
            echo "  --ui            Open Playwright UI"
            echo "  -v, --verbose   Show full playwright output"
            echo "  -h, --help      Show this help"
            ;;
        playwright/trace)
            echo "  -h, --help      Show this help"
            ;;
        bundle/build)
            echo "  -d, --db <database>     Database type (hypersonic|mysql|postgresql)"
            echo "  -f, --from-base <name>  Clone from a base bundle instead of building from scratch"
            echo "  -n, --no-refresh        Skip the auto-refresh after a --from-base build (requires --from-base)"
            echo "  -a, --auto-base-build   After build, snapshot the bundle as a new base bundle"
            echo "  -c, --clean             Run 'worktree clean' twice before the build (scratch builds only)"
            echo "  -q, --quiet             Hide full ant/git output (unless error)"
            echo "  -y, --yes               Skip confirmation for deleting existing bundle"
            echo "  -s, --skip-if-exists    Skip build if bundle directory already exists"
            echo "  -h, --help              Show this help"
            ;;
        bundle/refresh)
            echo "  -q, --quiet     Hide ant output"
            echo "  -v, --verbose   Show full ant output (default)"
            echo "  -h, --help      Show this help"
            ;;
        bundle/rebase)
            echo "  -f, --from-base <name>  Target base bundle to rebuild from (required)"
            echo "  -y, --yes               Skip confirmation prompt"
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        base/build)
            echo "  -b, --branch <branch>   Source branch to snapshot (default: <name>)"
            echo "  -y, --yes               Skip confirmation when overwriting an existing base"
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        base/list)
            echo "  --names                 Print only base names (one per line)"
            echo "  -h, --help              Show this help"
            ;;
        base/info)
            echo "  -h, --help              Show this help"
            ;;
        base/refresh)
            echo "  -b, --branch <branch>   Source branch to snapshot (default: <name>)"
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        base/sync)
            echo "  -y, --yes               Skip confirmation prompt"
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        base/remove)
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        bundle/start)
            echo "  --no-warmup     Don't send the first HTTP requests that make the portal initialize"
            echo "  -v, --verbose   Show full ant output (catalina log always shown)"
            echo "  -h, --help      Show this help"
            ;;
        bundle/kill)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            echo "  Note: refuses (even with -y) when the process on the bundle's HTTP port is not this bundle's server"
            ;;
        bundle/reset)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        bundle/cd)
            echo "  -h, --help   Show this help"
            ;;
        bundle/remove)
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        bundle/info)
            echo "  -h, --help      Show this help"
            ;;
        bundle/list)
            echo "  --names         Print only bundle names (one per line)"
            echo "  -h, --help      Show this help"
            ;;
        bundle/env)
            echo "  -h, --help      Show this help"
            echo "  Note: intended for use with 'eval', e.g. eval \"\$(lp bundle env)\""
            ;;
        bundle/status)
            echo "  -h, --help      Show this help"
            echo "  Note: read-only; prints KEY=value lines, never the database password"
            ;;
        bundle/properties)
            echo "  -d, --db <database>     Database type (hypersonic|mysql|postgresql)"
            echo "  -r, --reset-db          Drop and recreate the branch database if it already exists"
            echo "  -v, --verbose           Show full output"
            echo "  -h, --help              Show this help"
            ;;
        bundle/ports)
            echo "  -p, --port-offset <N>  Use this port offset (0-99) and save it for the bundle"
            echo "  -r, --reassign         Drop the saved offset and pick the lowest free one"
            echo "  -v, --verbose          Show full output"
            echo "  -h, --help             Show this help"
            echo "  Note: each port = Liferay default + (PORT_BASELINE - 8080) + offset; master gets PORT_BASELINE (offsets on only)"
            echo "  Note: after changing PORT_BASELINE (even by hand), re-run 'lp bundle ports <branch>' for each bundle and restart running ones"
            ;;
        mysql/reset)
            echo "  -v, --verbose   Show full docker output"
            echo "  -h, --help      Show this help"
            ;;
        mysql/remove)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        mysql/start)
            echo "  -r, --reset-db  Drop and recreate the database if it already exists"
            echo "  -v, --verbose   Show full docker output"
            echo "  -h, --help      Show this help"
            ;;
        postgresql/remove)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        postgresql/reset)
            echo "  -v, --verbose   Show full docker output"
            echo "  -h, --help      Show this help"
            ;;
        postgresql/start)
            echo "  -r, --reset-db  Drop and recreate the database if it already exists"
            echo "  -v, --verbose   Show full docker output"
            echo "  -h, --help      Show this help"
            ;;
        session/list)
            echo "      --backend <name>  Only list this backend (tmux or zellij); default: every installed backend"
            echo "  -h, --help        Show this help"
            echo "  Note: Lists the sessions of every installed backend; --backend limits it to one."
            ;;
        session/start)
            echo "  -n, --no-build           Create the bundle window but don't start the build automatically"
            echo "  -b, --build-only         Build the bundle but don't start the server automatically"
            echo "  -d, --description        Add a brief description to the session"
            echo "  -s, --status             Set a status (pending, progress, review, important, ready)"
            echo "  -f, --from-base <name>   Clone from a base bundle instead of building from scratch"
            echo "      --backend <name>     Session backend: tmux (default) or zellij; overrides SESSION_BACKEND"
            echo "  -h, --help               Show this help"
            echo "  Note: With tmux, requires 3.2 or newer. 'lazygit' is recommended for the git window."
            echo "  Note: -d and -s only work with tmux; zellij refuses them."
            echo "  Note: Every window sees LP_SESSION_NAME, LP_BRANCH, LP_WORKTREE_DIR and LP_BUNDLE_DIR."
            echo "        Example config line: SESSION_CUSTOM_WINDOWS='agent:claude --name \"\$LP_SESSION_NAME\"'"
            ;;
        session/stop)
            echo "      --backend <name>  Only look for the session on this backend (tmux or zellij)"
            echo "  -h, --help        Show this help"
            echo "  Note: Without --backend, finds the session on any installed backend."
            ;;
        session/enter)
            echo "      --backend <name>  Only look for the session on this backend (tmux or zellij)"
            echo "  -h, --help        Show this help"
            echo "  Note: Without --backend, finds the session on any installed backend."
            ;;
        session/exit)
            echo "  -h, --help      Show this help"
            ;;
        session/add)
            echo "  -c, --command <cmd>  Run a command in the new window"
            echo "  -h, --help           Show this help"
            echo "  Note: The command can use LP_SESSION_NAME, LP_BRANCH, LP_WORKTREE_DIR and LP_BUNDLE_DIR."
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        session/rebuild)
            echo "  -h, --help      Show this help"
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        session/restart)
            echo "  -h, --help      Show this help"
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        session/describe)
            echo "  -h, --help      Show this help"
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        session/status)
            echo "  -h, --help      Show this help"
            echo "  Valid statuses: pending, progress, review, important, ready"
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        session/update)
            echo "  -d, --describe <description>  Set or update the session description"
            echo "  -s, --status <status>        Set or update the session status"
            echo "  -h, --help                   Show this help"
            echo "  Note: tmux only. Takes no --backend: it acts on the session it runs in"
            echo "        (SESSION_BACKEND config outside a session) and refuses to run on zellij."
            ;;
        config/show)
            echo "  -h, --help   Show this help"
            ;;
        config/init)
            echo "  -h, --help   Show this help"
            ;;
        git/add-remote)
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        git/remove-remote)
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        git/update-master)
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        git/update-ee)
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        git/patch)
            echo "  -c, --commit    Apply the patch as a commit (default: leave changes uncommitted)"
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        git/bisect)
            echo "  -g, --good <commit>   The last known good commit (required)"
            echo "  -b, --bad <commit>    The first known bad commit (required)"
            echo "      --backend <name>  Session backend: tmux (default) or zellij; overrides SESSION_BACKEND"
            echo "  -h, --help            Show this help"
            ;;
        self/update)
            echo "  -v, --verbose   Show full git output"
            echo "  -h, --help      Show this help"
            ;;
        modules/changed)
            echo "  -u, --uncommitted        Include only modules with uncommitted work"
            echo "  -b, --base <branch>      Base branch to compare against (default: master)"
            echo "      --base-commit <ref>  Exclusive base commit; overrides --base (no merge-base)"
            echo "  -h, --help               Show this help"
            ;;
        modules/deploy)
            echo "  -c, --changed            Deploy all modules changed in the current branch"
            echo "  -u, --uncommitted        Deploy only modules with uncommitted work"
            echo "  -b, --base <branch>      Base branch to compare against for --changed (default: master)"
            echo "      --base-commit <ref>  Exclusive base commit; implies --changed, overrides --base"
            echo "  -n, --workers <n>        Number of parallel workers (default: 1)"
            echo "  -r, --restart            Run 'gw clean deploy' instead of just 'gw deploy'"
            echo "  -v, --verbose            Show full gradle output"
            echo "  -h, --help               Show this help"
            ;;
        database/status)
            echo "  -h, --help      Show this help"
            ;;
        database/reset)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        database/drop)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        database/switch)
            echo "  -h, --help      Show this help"
            ;;
        database/start)
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        database/stop)
            echo "  -h, --help      Show this help"
            ;;
        database/remove)
            echo "  -y, --yes       Skip confirmation prompt"
            echo "  -v, --verbose   Show full output"
            echo "  -h, --help      Show this help"
            ;;
        *)                echo "" ;;
    esac
}

# _lp_cmd_examples <ns> <cmd> — examples block (multi-line)
_lp_cmd_examples() {
    local cmd
    cmd=$(_lp_cmd_alias "$1" "$2")
    case "$1/$cmd" in
        worktree/add)
            echo "  lp worktree add main"
            echo "  lp worktree add -b LPS-12345 feature-xyz"
            echo "  lp worktree add -r origin feature-xyz"
            echo "  lp worktree add -c feature-abc"
            echo "  lp worktree add -s feature-xyz"
            echo "  lp worktree add --verbose main"
            ;;
        worktree/cd)
            echo "  lp worktree cd main"
            ;;
        worktree/list)
            echo "  lp worktree list"
            ;;
        worktree/path)
            echo "  lp worktree path LPD-12345"
            echo "  lp worktree path"
            echo "  lp worktree path --allow-missing LPD-12345"
            echo "  cd \"\$(lp worktree path LPD-12345)\""
            ;;
        worktree/remove)
            echo "  lp worktree remove main"
            echo "  lp worktree remove -b feature-xyz"
            echo "  lp worktree remove -y feat-a feat-b feat-c"
            ;;
        worktree/root)
            echo "  lp worktree root"
            ;;
        reference/get)
            echo "  lp reference get"
            ;;
        reference/set)
            echo "  lp reference set main"
            echo "  lp reference set             # uses current directory if in worktree"
            echo "  lp reference set -t          # explicitly use current worktree's branch"
            ;;
        reference/reset)
            echo "  lp reference reset"
            ;;
        portal/buildLang)
            echo "  lp portal buildLang"
            ;;
        portal/cdm)
            echo "  lp portal cdm"
            ;;
        portal/gw)
            echo "  lp portal gw clean deploy"
            echo "  lp portal gw -q clean deploy"
            ;;
        portal/sf)
            echo "  lp portal sf"
            echo "  lp portal sf --all"
            echo "  lp portal sf --extension java"
            echo "  lp portal sf --check JSONPackageJSONDependencyVersionCheck"
            ;;
        portal/setup)
            echo "  lp portal setup"
            echo "  lp portal setup LPD-12345"
            echo "  lp portal setup -q master"
            echo "  lp portal setup -s LPD-12345"
            ;;
        portal/sample)
            echo "  lp portal sample -c my-extension"
            echo "  lp portal sample --client-extension \"*-ext\" ee"
            ;;
        playwright/test)
            echo "  lp playwright test tests/my-test.spec.ts"
            echo "  lp playwright test -n 5 tests/flaky-test.spec.ts"
            echo "  lp playwright test -g 'my test title' tests/my-test.spec.ts"
            echo "  lp playwright test --ui tests/my-test.spec.ts"
            ;;
        playwright/trace)
            echo "  lp playwright trace playwright-report/trace.zip"
            echo "  lp playwright trace /path/to/trace.zip"
            ;;
        bundle/build)
            echo "  lp bundle build main"
            echo "  lp bundle build -q main"
            echo "  lp bundle build -y main"
            echo "  lp bundle build -s main"
            echo "  lp bundle build LPD-12345 --from-base master"
            echo "  lp bundle build LPD-12345 --from-base master --no-refresh"
            ;;
        bundle/refresh)
            echo "  lp bundle refresh"
            echo "  lp bundle refresh LPD-12345"
            ;;
        bundle/rebase)
            echo "  lp bundle rebase --from-base master-7.4"
            echo "  lp bundle rebase LPD-12345 --from-base master"
            echo "  lp bundle rebase LPD-12345 --from-base master -y"
            ;;
        base/build)
            echo "  lp base build master"
            echo "  lp base build snapshot-7-4 -b 7.4.x"
            ;;
        base/list)
            echo "  lp base list"
            echo "  lp base list --names"
            ;;
        base/info)
            echo "  lp base info master"
            ;;
        base/refresh)
            echo "  lp base refresh master"
            ;;
        base/sync)
            echo "  lp base sync LPD-12345"
            echo "  lp base sync           # auto-detect branch from cwd"
            echo "  lp base sync -y        # skip confirmation"
            ;;
        base/remove)
            echo "  lp base remove snapshot-7-4"
            ;;
        bundle/start)
            echo "  lp bundle start main"
            echo "  lp bundle start           # uses current directory"
            echo "  lp bundle start --no-warmup main"
            ;;
        bundle/kill)
            echo "  lp bundle kill"
            echo "  lp bundle kill main"
            ;;
        bundle/reset)
            echo "  lp bundle reset main"
            echo "  lp bundle reset -y"
            echo "  lp bundle reset"
            ;;
        bundle/cd)
            echo "  lp bundle cd main"
            ;;
        bundle/remove)
            echo "  lp bundle remove main"
            ;;
        bundle/info)
            echo "  lp bundle info"
            echo "  lp bundle info LPD-12345"
            ;;
        bundle/list)
            echo "  lp bundle list"
            echo "  lp bundle list --names"
            ;;
        bundle/env)
            echo "  eval \"\$(lp bundle env)\""
            echo "  eval \"\$(lp bundle env LPD-12345)\""
            ;;
        bundle/status)
            echo "  lp bundle status"
            echo "  lp bundle status LPD-12345"
            ;;
        bundle/db)
            echo "  lp bundle db mysql"
            echo "  lp bundle db postgresql"
            echo "  lp bundle db hypersonic feature-abc"
            ;;
        bundle/properties)
            echo "  lp bundle properties"
            echo "  lp bundle properties main"
            ;;
        bundle/ports)
            echo "  lp bundle ports"
            echo "  lp bundle ports main"
            echo "  lp bundle ports -p 7 feature-xyz"
            echo "  lp bundle ports -r feature-xyz"
            ;;
        mysql/reset)
            echo "  lp mysql reset"
            echo "  lp mysql reset -y"
            echo "  lp mysql reset feature-xyz"
            ;;
        mysql/start)
            echo "  lp mysql start"
            echo "  lp mysql start feature-xyz"
            echo "  lp mysql start -r feature-xyz"
            ;;
        mysql/stop)
            echo "  lp mysql stop"
            ;;
        mysql/drop)
            echo "  lp mysql drop feature-xyz"
            ;;
        mysql/status)
            echo "  lp mysql status"
            ;;
        mysql/remove)
            echo "  lp mysql remove"
            echo "  lp mysql remove -y"
            ;;
        postgresql/reset)
            echo "  lp postgresql reset"
            echo "  lp postgresql reset -y"
            echo "  lp postgresql reset feature-xyz"
            ;;
        postgresql/start)
            echo "  lp postgresql start"
            echo "  lp postgresql start feature-xyz"
            echo "  lp postgresql start -r feature-xyz"
            ;;
        postgresql/stop)
            echo "  lp postgresql stop"
            ;;
        postgresql/drop)
            echo "  lp postgresql drop feature-xyz"
            ;;
        postgresql/status)
            echo "  lp postgresql status"
            ;;
        postgresql/remove)
            echo "  lp postgresql remove"
            echo "  lp postgresql remove -y"
            ;;
        session/list)
            echo "  lp session list"
            ;;
        session/start)
            echo "  lp session start main"
            echo "  lp session start -b main"
            echo "  lp session start -d 'Bug fix for LPS-123' main"
            echo "  lp session start -n main"
            ;;
        session/stop)
            echo "  lp session stop main"
            ;;
        session/enter)
            echo "  lp session enter main"
            ;;
        session/exit)
            echo "  lp session exit"
            ;;
        session/add)
            echo "  lp session add logs"
            echo "  lp session add -c gemini"
            echo "  lp session add -c \"gemini --help\" gemini-help"
            ;;
        session/rebuild)
            echo "  lp session rebuild"
            ;;
        session/restart)
            echo "  lp session restart"
            ;;
        session/describe)
            echo "  lp session describe 'Fixing LPS-12345'"
            echo "  lp session describe main 'Preparing for release'"
            ;;
        session/status)
            echo "  lp session status ready"
            echo "  lp session status main progress"
            ;;
        session/update)
            echo "  lp session update -d 'Fixing LPS-123' -s 'progress'"
            echo "  lp session update main -s 'ready'"
            ;;
        config/show)
            echo "  lp config"
            ;;
        config/init)
            echo "  lp config init"
            ;;
        git/add-remote)
            echo "  lp git add-remote upstream https://github.com/liferay/liferay-portal.git"
            ;;
        git/remove-remote)
            echo "  lp git remove-remote upstream"
            ;;
        git/update-master)
            echo "  lp git update-master"
            ;;
        git/update-ee)
            echo "  lp git update-ee"
            ;;
        git/patch)
            echo "  lp git patch https://example.com/fix.patch"
            echo "  lp git patch --commit https://example.com/fix.patch"
            ;;
        git/bisect)
            echo "  lp git bisect -g v7.4.3.100-ga100 -b master"
            echo "  lp git bisect -g 4a5b6c7 -b 1a2b3c4 my-fix-branch"
            ;;
        self/update)
            echo "  lp self update"
            echo "  lp self update -v"
            ;;
        modules/changed)
            echo "  lp modules changed"
            echo "  lp modules changed -b ee"
            echo "  lp modules changed --uncommitted"
            ;;
        modules/deploy)
            echo "  lp modules deploy"
            echo "  lp modules deploy modules/apps/portal-workflow/portal-workflow-api"
            echo "  lp modules deploy --changed"
            echo "  lp modules deploy --uncommitted"
            echo "  lp modules deploy -n 4 -c"
            echo "  lp modules deploy -r"
            echo "  lp modules deploy -c -b ee"
            ;;
        database/status)
            echo "  lp database status"
            echo "  lp database status feature-xyz"
            ;;
        database/reset)
            echo "  lp database reset"
            echo "  lp database reset -y feature-xyz"
            ;;
        database/drop)
            echo "  lp database drop feature-xyz"
            ;;
        database/switch)
            echo "  lp database switch mysql"
            echo "  lp database switch postgresql"
            echo "  lp database switch hypersonic feature-xyz"
            ;;
        database/start)
            echo "  lp database start"
            echo "  lp database start feature-xyz"
            ;;
        database/stop)
            echo "  lp database stop"
            ;;
        database/remove)
            echo "  lp database remove"
            echo "  lp database remove -y"
            ;;
        *)
            echo "  (none)"
            ;;
    esac
}

# ---------------------------------------------------------------------------
# Help display — lp_top_level_help, lp_namespace_help
# ---------------------------------------------------------------------------

# lp_top_level_help — print all namespaces and their commands with descriptions
lp_top_level_help() {
    if [[ -n "$ZSH_VERSION" ]]; then
        setopt local_options sh_word_split typeset_silent
    fi
    local ns ns_desc ns_alias cmds cmd desc
    echo "Usage: lp <namespace> <command> [args...]"
    echo "   or: lp gw [branch] [tasks...]"
    echo ""
    for ns in $_LP_NAMESPACES; do
        ns_desc=$(_lp_ns_desc "$ns")
        ns_alias=$(_lp_ns_alias_for "$ns")
        if [[ -n "$ns_alias" ]]; then
            echo "$ns ($ns_alias)  —  $ns_desc"
        else
            echo "$ns  —  $ns_desc"
        fi
        cmds=$(_lp_ns_cmds "$ns")
        for cmd in $cmds; do
            desc=$(_lp_cmd_desc "$ns" "$cmd")
            printf "  %-10s  %s\n" "$cmd" "$desc"
        done
        echo ""
    done

    echo "Run 'lp <namespace> help' for details on a namespace."
    echo "Run 'lp <namespace> <command> --help' for details on a command."
    echo ""
    echo "Tip: source completions.sh to enable tab completion for branch names."
}

# lp_namespace_help <ns> — print all commands in a namespace with synopsis and example
lp_namespace_help() {
    if [[ -n "$ZSH_VERSION" ]]; then
        setopt local_options sh_word_split typeset_silent
    fi
    local ns="$1"
    local ns_desc cmds cmd desc usage example
    ns_desc=$(_lp_ns_desc "$ns")
    echo "lp $ns  —  $ns_desc"
    echo ""
    cmds=$(_lp_ns_cmds "$ns")
    for cmd in $cmds; do
        desc=$(_lp_cmd_desc "$ns" "$cmd")
        usage=$(_lp_cmd_usage "$ns" "$cmd")
        example=$(_lp_cmd_examples "$ns" "$cmd" | head -1)
        printf "  %-10s  %s\n" "$cmd" "$desc"
        printf "  %-10s  Usage:   %s\n" "" "$usage"
        printf "  %-10s  Example: %s\n" "" "$example"
        echo ""
    done
    echo "Run 'lp $ns <command> --help' for full options on a command."
}

# lp_print_command_help <ns> <cmd> — print full help for a specific command
lp_print_command_help() {
    local ns="$1"
    local cmd="$2"
    local desc usage opts examples

    desc=$(_lp_cmd_desc "$ns" "$cmd")
    usage=$(_lp_cmd_usage "$ns" "$cmd")
    opts=$(_lp_cmd_opts "$ns" "$cmd")
    examples=$(_lp_cmd_examples "$ns" "$cmd")

    echo "$desc"
    echo ""
    echo "Usage: $usage"
    
    if [[ -n "$opts" ]]; then
        echo ""
        echo "Options:"
        echo "$opts"
    fi

    if [[ -n "$examples" ]]; then
        echo ""
        echo "Examples:"
        echo "$examples"
    fi
}
