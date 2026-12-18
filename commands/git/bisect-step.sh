#!/bin/bash

source "$_LP_SCRIPTS_DIR/lib/init.sh"
source "$_LP_SCRIPTS_DIR/lib/session.sh"

abort_bisect() {
	lp_error "$1"

	exit 128
}

parse_arguments() {
	BRANCH_ARG=""

	while [[ $# -gt 0 ]]; do
		case "$1" in
			--backend)
				_lp_session_backend_take_flag "$2" || exit 128
				shift 2
				;;
			--verbose|-v)
				shift
				;;
			-*)
				abort_bisect "Unknown option: $1"
				;;
			*)
				[[ -z "$BRANCH_ARG" ]] && BRANCH_ARG="$1"
				shift
				;;
		esac
	done
}

select_backend() {
	BACKEND=$(_lp_session_backend_choose) || exit 128
	_lp_session_backend_require "$BACKEND" || exit 128
}

get_total_steps() {
	local session_name="$1"
	local bundle_dir="$2"
	local total=1 # start build is always executed

	_lp_session_backend_find "$session_name" all >/dev/null && ((total++))
	[[ -d "$bundle_dir" ]] && ((total++))
	echo "$total"
}

clean_up_existing_session() {
	local session_name="$1"
	local old_backend

	old_backend=$(_lp_session_backend_find "$session_name" all) || return 0

	lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Cleaning up existing $old_backend session '$session_name'"

	_lp_session_backend "$old_backend" kill "$session_name" || abort_bisect "Failed to clean up existing $old_backend session '$session_name'."
	((CURRENT_STEP++))
}

remove_existing_bundle() {
	local bundle_dir="$1"

	if [[ -d "$bundle_dir" ]]; then
		lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Removing existing bundle directory '$bundle_dir'"

		rm -rf "$bundle_dir" || abort_bisect "Failed to remove existing bundle directory '$bundle_dir'."
		((CURRENT_STEP++))
	fi
}

start_build_session() {
	local session_name="$1"
	local worktree_dir="$2"

	lp_step "$CURRENT_STEP" "$TOTAL_STEPS" "Starting build and bundle in $BACKEND session '$session_name'"
	lp_info "Command: lp bundle build -y && lp bundle start"

	local tmp_bisect
	tmp_bisect=$(mktemp) || abort_bisect "Failed to create temporary build script."
	echo "source \"$_LP_SCRIPTS_DIR/lp.sh\"; lp bundle build -y && lp bundle start" > "$tmp_bisect" || abort_bisect "Failed to write temporary build script."
	echo "rm -f \"$tmp_bisect\"" >> "$tmp_bisect" || abort_bisect "Failed to write temporary build script."

	_lp_session_backend "$BACKEND" new_detached "$session_name" "$worktree_dir" "$tmp_bisect" || abort_bisect "Failed to start $BACKEND session '$session_name'."

	lp_info "Monitoring the build:"
	lp_info "  $(_lp_session_backend "$BACKEND" attach_hint "$session_name")"
	lp_info ""
	((CURRENT_STEP++))
}

get_user_verdict() {
	local current_commit="$1"

	lp_info "Once the portal is ready, provide your verdict below."

	while true; do
		read -p "Result for $current_commit? [g]ood / [b]ad / [s]kip: " choice

		case "$choice" in
			g|good)
				lp_success "Marking $current_commit as GOOD"

				return 0 2>/dev/null || exit 0
				;;
			b|bad)
				lp_error "Marking $current_commit as BAD"

				return 1 2>/dev/null || exit 1
				;;
			s|skip)
				lp_info "Skipping $current_commit"

				return 125 2>/dev/null || exit 125
				;;
			*)
				lp_info "Invalid choice. Please enter g, b, or s."
				;;
		esac
	done
}

main() {
	lp_init_command "git" "bisect-step" "$@"

	parse_arguments "$@" || exit 128

	local branch="$BRANCH_ARG"

	if [[ -z "$branch" ]]; then
		abort_bisect "Error: Branch name is required for bisect-step."
	fi

	select_backend || exit 128

	lp_branch_vars "$branch" || abort_bisect "Failed to resolve branch vars for '$branch'."

	local session_name="lp-bisect-$branch"
	local current_commit
	current_commit=$(git rev-parse --short HEAD) || abort_bisect "Failed to resolve current commit."

	echo ""
	lp_info "------------------------------------------------------------"
	lp_info "Bisection Step: Testing commit $current_commit"

	git bisect log | grep -v "^#" | head -n 1
	[[ "${PIPESTATUS[0]}" -eq 0 ]] || abort_bisect "Failed to read git bisect log."
	echo ""

	TOTAL_STEPS=$(get_total_steps "$session_name" "$BUNDLE_DIR")
	CURRENT_STEP=1

	clean_up_existing_session "$session_name" || return $?
	remove_existing_bundle "$BUNDLE_DIR" || return $?
	start_build_session "$session_name" "$WORKTREE_DIR" || return $?
	get_user_verdict "$current_commit"
}

main "$@"
