#!/usr/bin/env bash

set -euo pipefail

readonly BASE_COMMIT="fd132028513748238be1762e57893bbca9fcf179"
readonly TARGET_TREE="7b8ff06e2c8d590eb4baf49061ee57ceb36ce891"
readonly PATCH_SHA256="920f2973f478f897c298fbc2d440d529bfd901b1c86acbec7c019131f56accef"

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
KIT_ROOT="$(CDPATH='' cd -- "${SCRIPT_DIR}/.." && pwd -P)"
PATCH_FILE="${KIT_ROOT}/patches/teacher30-f2-v0.1.0.patch"

usage() {
	cat <<'EOF'
Usage: scripts/apply.sh --px4 /absolute/path/to/PX4-Autopilot

The target must be a completely clean checkout at official PX4 commit
fd132028513748238be1762e57893bbca9fcf179 (tag v1.18.0-beta1).

The script verifies the patch and resulting Git tree before modifying the real
index/worktree. On success, all Teacher30 changes are left staged for review;
the script does not create a commit.
EOF
}

fail() {
	printf 'apply.sh: error: %s\n' "$*" >&2
	exit 1
}

PX4_ARGUMENT=""

while (($# > 0)); do
	case "$1" in
	--px4)
		(($# >= 2)) || fail "--px4 requires a path"
		PX4_ARGUMENT="$2"
		shift 2
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		fail "unknown argument: $1"
		;;
	esac
done

[[ -n "${PX4_ARGUMENT}" ]] || {
	usage >&2
	exit 2
}

command -v git >/dev/null 2>&1 || fail "git is required"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required"
command -v mktemp >/dev/null 2>&1 || fail "mktemp is required"
[[ -f "${PATCH_FILE}" ]] || fail "patch file is missing: ${PATCH_FILE}"

PX4_ROOT="$(git -C "${PX4_ARGUMENT}" rev-parse --show-toplevel 2>/dev/null)" \
	|| fail "--px4 is not inside a Git worktree: ${PX4_ARGUMENT}"
PX4_ROOT="$(CDPATH='' cd -- "${PX4_ROOT}" && pwd -P)"
REQUESTED_ROOT="$(CDPATH='' cd -- "${PX4_ARGUMENT}" && pwd -P)"

[[ "${REQUESTED_ROOT}" == "${PX4_ROOT}" ]] \
	|| fail "pass the PX4 repository root, not a subdirectory: ${PX4_ROOT}"

ACTUAL_HEAD="$(git -C "${PX4_ROOT}" rev-parse HEAD)"
[[ "${ACTUAL_HEAD}" == "${BASE_COMMIT}" ]] || fail \
	"wrong PX4 base: expected ${BASE_COMMIT}, got ${ACTUAL_HEAD}"

[[ -z "$(git -C "${PX4_ROOT}" status --porcelain=v1 --untracked-files=normal)" ]] \
	|| fail "PX4 index/worktree is not completely clean"

for state_path in rebase-apply rebase-merge sequencer MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
	resolved_state="$(git -C "${PX4_ROOT}" rev-parse --git-path "${state_path}")"

	if [[ "${resolved_state}" != /* ]]; then
		resolved_state="${PX4_ROOT}/${resolved_state}"
	fi

	[[ ! -e "${resolved_state}" ]] || fail "unfinished Git operation: ${state_path}"
done

ACTUAL_PATCH_SHA="$(sha256sum "${PATCH_FILE}")"
ACTUAL_PATCH_SHA="${ACTUAL_PATCH_SHA%% *}"
[[ "${ACTUAL_PATCH_SHA}" == "${PATCH_SHA256}" ]] || fail \
	"patch SHA-256 mismatch: expected ${PATCH_SHA256}, got ${ACTUAL_PATCH_SHA}"

git -C "${PX4_ROOT}" apply --check --index --whitespace=error-all "${PATCH_FILE}" \
	|| fail "patch does not apply cleanly to the exact base"

PREVIEW_DIR="$(mktemp -d "${TMPDIR:-/tmp}/teacher30-apply.XXXXXX")"
PREVIEW_DIR="$(CDPATH='' cd -- "${PREVIEW_DIR}" && pwd -P)"
PREVIEW_INDEX="${PREVIEW_DIR}/index"

cleanup_preview() {
	local status=$?
	trap - EXIT

	if [[ -e "${PREVIEW_INDEX}" ]] && ! unlink -- "${PREVIEW_INDEX}"; then
		printf 'apply.sh: warning: could not remove temporary index: %s\n' \
			"${PREVIEW_INDEX}" >&2
	fi

	if [[ -e "${PREVIEW_INDEX}.lock" ]] && ! unlink -- "${PREVIEW_INDEX}.lock"; then
		printf 'apply.sh: warning: could not remove temporary lock: %s\n' \
			"${PREVIEW_INDEX}.lock" >&2
	fi

	if ! rmdir -- "${PREVIEW_DIR}"; then
		printf 'apply.sh: warning: could not remove temporary directory: %s\n' \
			"${PREVIEW_DIR}" >&2
	fi

	exit "${status}"
}

trap cleanup_preview EXIT

GIT_INDEX_FILE="${PREVIEW_INDEX}" git -C "${PX4_ROOT}" read-tree HEAD
GIT_INDEX_FILE="${PREVIEW_INDEX}" git -C "${PX4_ROOT}" apply \
	--cached --whitespace=error-all "${PATCH_FILE}"
PREVIEW_TREE="$(GIT_INDEX_FILE="${PREVIEW_INDEX}" git -C "${PX4_ROOT}" write-tree)"
[[ "${PREVIEW_TREE}" == "${TARGET_TREE}" ]] || fail \
	"preview tree mismatch: expected ${TARGET_TREE}, got ${PREVIEW_TREE}"

git -C "${PX4_ROOT}" apply --index --whitespace=error-all "${PATCH_FILE}"

if ! git -C "${PX4_ROOT}" diff --quiet --ignore-submodules=none \
		|| [[ -n "$(git -C "${PX4_ROOT}" ls-files --others --exclude-standard)" ]]; then
	fail "patch was applied, but concurrent or unexpected worktree changes were detected; do not continue"
fi

ACTUAL_TREE="$(git -C "${PX4_ROOT}" write-tree)"
[[ "${ACTUAL_TREE}" == "${TARGET_TREE}" ]] || fail \
	"patch was applied but the post-apply tree mismatched; do not continue and request support"

printf 'Teacher30/F2 patch applied successfully.\n'
printf 'PX4 base commit: %s\n' "${BASE_COMMIT}"
printf 'Verified target tree: %s\n' "${ACTUAL_TREE}"
printf 'Changes are staged but not committed. Review with:\n'
printf '  git -C %q diff --cached --stat\n' "${PX4_ROOT}"
printf 'Next: follow README.md to export the explicit model ZIP, run parity, and build.\n'
