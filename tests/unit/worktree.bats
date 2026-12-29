#!/usr/bin/env bats

load "../command_helper"

setup() {
    lp_command_setup
}

teardown() {
    lp_command_teardown
}

@test "remove refuses to touch the master branch" {
    lp_stub git 0
    lp_stub tmux 1

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y master

    [ "$status" -eq 1 ]
    ! grep -q "worktree remove" "$CALLS_LOG"
}

@test "remove stops a branch's own steps on a failed git worktree remove, but keeps other branches going" {
    mkdir -p "$HOME/dev/bundles/A" "$HOME/dev/bundles/B"
    lp_stub git '[[ "$*" == *"worktree remove"*"-A"* ]] && exit 1; exit 0'
    lp_stub tmux 1

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y -b A B

    [ "$status" -eq 1 ]
    [ -d "$HOME/dev/bundles/A" ]
    ! grep -q "branch -D A" "$CALLS_LOG"
    grep -q "worktree remove.*-B" "$CALLS_LOG"
    grep -q "branch -D B" "$CALLS_LOG"
    [[ "$output" == *"A"* ]]
}

@test "remove stops a branch's steps when killing its session fails" {
    lp_stub tmux '[[ "$*" == *"kill-session"* ]] && exit 1; exit 0'
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y A

    [ "$status" -eq 1 ]
    ! grep -q "worktree remove" "$CALLS_LOG"
}

_stub_postgresql_branch() {
    local branch="$1"
    local drop_exit_code="$2"
    mkdir -p "$HOME/dev/bundles/$branch"
    echo "jdbc.default.driverClassName=org.postgresql.Driver" \
        > "$HOME/dev/bundles/$branch/portal-ext.properties"
    lp_stub docker "case \"\$*\" in
        ps*) echo postgresql ;;
        *pg_database*) echo 1 ;;
        *'drop database'*) exit $drop_exit_code ;;
    esac"
    lp_stub tmux 1
    lp_stub git 0
}

@test "remove drops the branch's database before deleting its worktree and bundle" {
    _stub_postgresql_branch feat 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y -b feat

    [ "$status" -eq 0 ]
    [[ "$output" == *"[1/4] Dropping database 'feat'"* ]]
    [[ "$output" == *"[4/4] Deleting local branch 'feat'"* ]]
    [ ! -d "$HOME/dev/bundles/feat" ]
    local drop_line worktree_line
    drop_line=$(grep -n 'drop database if exists "feat"' "$CALLS_LOG" | cut -d: -f1)
    worktree_line=$(grep -n "worktree remove" "$CALLS_LOG" | cut -d: -f1)
    [ "$drop_line" -lt "$worktree_line" ]
}

@test "remove keeps the worktree and bundle when dropping the database fails" {
    _stub_postgresql_branch feat 1

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y -b feat

    [ "$status" -eq 1 ]
    [ -d "$HOME/dev/bundles/feat" ]
    ! grep -q "worktree remove" "$CALLS_LOG"
    ! grep -q "branch -D" "$CALLS_LOG"
}

@test "remove warns that the database was not checked when its container is stopped" {
    _stub_postgresql_branch feat 0
    lp_stub docker 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -b feat <<< "y"

    [ "$status" -eq 0 ]
    [[ "$output" == *"- database: not checked, the postgresql container is not running"* ]]
    [[ "$output" == *"Warning: database 'feat' not checked"* ]]
    [[ "$output" == *"[3/3] Deleting local branch 'feat'"* ]]
    [ ! -d "$HOME/dev/bundles/feat" ]
}

@test "remove does not warn about a container for a hypersonic bundle" {
    mkdir -p "$HOME/dev/bundles/feat"
    : > "$HOME/dev/bundles/feat/portal-ext.properties"
    lp_stub docker 0
    lp_stub tmux 1
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y feat

    [ "$status" -eq 0 ]
    [[ "$output" != *"Warning"* ]]
    [ -z "$(grep -E '^(docker|podman) ' "$CALLS_LOG")" ]
}

_assert_database_left_unchecked() {
    local reason="$1"

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -b feat <<< "y"

    [ "$status" -eq 0 ]
    [[ "$output" == *"- database: not checked, $reason"* ]]
    [[ "$output" == *"Warning: database 'feat' not checked, $reason. It may be left behind."* ]]
    [ -z "$(grep 'drop database' "$CALLS_LOG")" ]
    [ ! -d "$HOME/dev/bundles/feat" ]
}

@test "remove warns that the database was not checked when the engine does not answer" {
    _stub_postgresql_branch feat 0
    lp_stub docker 1

    _assert_database_left_unchecked "the container engine did not answer"
}

@test "remove warns that the database was not checked when the server does not answer" {
    _stub_postgresql_branch feat 0
    lp_stub docker "case \"\$*\" in
        ps*) echo postgresql ;;
        *) exit 1 ;;
    esac"

    _assert_database_left_unchecked "the postgresql server did not answer"
}

@test "remove ends a branch's zellij session when zellij holds it" {
    printf 'feat [Created 1m ago] \n' > "$TEST_HOME/sessions.txt"
    lp_stub zellij "[[ \"\$1\" == list-sessions ]] && cat $TEST_HOME/sessions.txt; exit 0"
    lp_stub tmux 1
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y feat

    [ "$status" -eq 0 ]
    grep -q "^zellij delete-session --force feat$" "$CALLS_LOG"
    ! grep -q "kill-session" "$CALLS_LOG"
}

@test "remove ends a dotted branch's tmux session under its sanitized name" {
    lp_stub tmux 0
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y rel-7.4

    [ "$status" -eq 0 ]
    grep -q "^tmux kill-session -t rel-7_4$" "$CALLS_LOG"
}

@test "remove rejects an unknown --backend" {
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y --backend screen feat

    [ "$status" -eq 1 ]
    ! grep -q "worktree remove" "$CALLS_LOG"
}

@test "remove --backend narrows the session search to that backend" {
    lp_stub tmux 0
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y --backend zellij feat

    [ "$status" -eq 0 ]
    ! grep -q "kill-session" "$CALLS_LOG"
}

@test "remove fails before touching anything when the configured backend is invalid" {
    echo 'SESSION_BACKEND="bogus"' >> "$XDG_CONFIG_HOME/lp/config"
    lp_stub tmux 0
    lp_stub git 0

    run "$_LP_SCRIPTS_DIR/commands/worktree/remove.sh" -y feat

    [ "$status" -eq 1 ]
    ! grep -q "worktree remove" "$CALLS_LOG"
    ! grep -q "kill-session" "$CALLS_LOG"
}

@test "add (sourced) stops before copying .serena when git worktree add fails" {
    mkdir -p "$HOME/dev/projects/liferay-portal/.serena"
    lp_stub git '[[ "$*" == *"worktree add"* ]] && exit 1; exit 0'

    run lp_source_run bash "$_LP_SCRIPTS_DIR/commands/worktree/add.sh" newbranch

    [ "$status" -ne 0 ]
    [ ! -e "$HOME/dev/projects/liferay-portal-newbranch/.serena" ]
}

@test "clean restores preserved files and fails when git clean fails" {
    local repo="$HOME/dev/projects/liferay-portal-feat"
    mkdir -p "$repo"
    git init -q "$repo"
    mkdir -p "$repo/.idea"
    echo "marker" > "$repo/.idea/marker.txt"

    local real_git
    real_git=$(command -v git)

    lp_stub ant 0
    lp_stub git "$(cat <<EOF
if [[ "\$*" == *"clean -fdX"* ]]; then
    rm -rf .idea
    exit 1
fi
exec "$real_git" "\$@"
EOF
)"

    cd "$repo"
    run "$_LP_SCRIPTS_DIR/commands/worktree/clean.sh" -y feat

    [ "$status" -ne 0 ]
    [ -d "$repo/.idea" ]
    [ -f "$repo/.idea/marker.txt" ]
}

@test "clean runs inside the target worktree regardless of the caller's cwd" {
    local repo="$HOME/dev/projects/liferay-portal-feat"
    mkdir -p "$repo"
    git init -q "$repo"
    echo "ignored.txt" > "$repo/.gitignore"

    local elsewhere="$TEST_HOME/elsewhere"
    mkdir -p "$elsewhere"
    git init -q "$elsewhere"
    echo "ignored.txt" > "$elsewhere/.gitignore"
    echo "marker" > "$elsewhere/ignored.txt"

    local real_git
    real_git=$(command -v git)

    lp_stub ant 'echo "$PWD" >> '"$CALLS_LOG"
    lp_stub git "$(cat <<EOF
if [[ "\$*" == *"clean -fdX"* ]]; then
    echo "\$PWD" >> "$CALLS_LOG"
fi
exec "$real_git" "\$@"
EOF
)"

    cd "$elsewhere"
    run "$_LP_SCRIPTS_DIR/commands/worktree/clean.sh" -y feat

    [ "$status" -eq 0 ]
    [ -f "$elsewhere/ignored.txt" ]
    grep -qF "$repo" "$CALLS_LOG"
    ! grep -qF "$elsewhere" "$CALLS_LOG"
}

@test "clean does not attempt git clean when ant fails" {
    local repo="$HOME/dev/projects/liferay-portal-feat"
    mkdir -p "$repo"
    git init -q "$repo"

    lp_stub ant 1
    lp_stub git 0

    cd "$repo"
    run "$_LP_SCRIPTS_DIR/commands/worktree/clean.sh" -y feat

    ! grep -q "clean -fdX" "$CALLS_LOG"
}
