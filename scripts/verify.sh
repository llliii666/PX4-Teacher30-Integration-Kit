#!/usr/bin/env bash

set -euo pipefail

readonly BASE_COMMIT="fd132028513748238be1762e57893bbca9fcf179"
readonly TARGET_TREE="7b8ff06e2c8d590eb4baf49061ee57ceb36ce891"
readonly PATCH_SHA256="920f2973f478f897c298fbc2d440d529bfd901b1c86acbec7c019131f56accef"

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
KIT_ROOT="$(CDPATH='' cd -- "${SCRIPT_DIR}/.." && pwd -P)"
PATCH_FILE="${KIT_ROOT}/patches/teacher30-f2-v0.1.0.patch"

fail() {
	printf 'verify.sh: error: %s\n' "$*" >&2
	exit 1
}

if [[ "$#" != 2 || "$1" != "--px4" ]]; then
	printf 'Usage: scripts/verify.sh --px4 /absolute/path/to/PX4-Autopilot\n' >&2
	exit 2
fi

command -v git >/dev/null 2>&1 || fail "git is required"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required"
[[ -f "${PATCH_FILE}" ]] || fail "patch file is missing: ${PATCH_FILE}"

PX4_ROOT="$(git -C "$2" rev-parse --show-toplevel 2>/dev/null)" \
	|| fail "--px4 is not inside a Git worktree: $2"
PX4_ROOT="$(CDPATH='' cd -- "${PX4_ROOT}" && pwd -P)"
REQUESTED_ROOT="$(CDPATH='' cd -- "$2" && pwd -P)"

[[ "${REQUESTED_ROOT}" == "${PX4_ROOT}" ]] \
	|| fail "pass the PX4 repository root, not a subdirectory: ${PX4_ROOT}"

for state_path in rebase-apply rebase-merge sequencer MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
	resolved_state="$(git -C "${PX4_ROOT}" rev-parse --git-path "${state_path}")"

	if [[ "${resolved_state}" != /* ]]; then
		resolved_state="${PX4_ROOT}/${resolved_state}"
	fi

	[[ ! -e "${resolved_state}" ]] || fail "unfinished Git operation: ${state_path}"
done

ACTUAL_PATCH_SHA="$(sha256sum "${PATCH_FILE}")"
ACTUAL_PATCH_SHA="${ACTUAL_PATCH_SHA%% *}"
[[ "${ACTUAL_PATCH_SHA}" == "${PATCH_SHA256}" ]] \
	|| fail "integration-kit patch SHA-256 mismatch"

git -C "${PX4_ROOT}" diff --quiet --ignore-submodules=none \
	|| fail "PX4 contains unstaged tracked changes"
[[ -z "$(git -C "${PX4_ROOT}" ls-files --others --exclude-standard)" ]] \
	|| fail "PX4 contains untracked, non-ignored files"
git -C "${PX4_ROOT}" diff --cached --check \
	|| fail "staged changes contain whitespace errors"

ACTUAL_TREE="$(git -C "${PX4_ROOT}" write-tree)"
[[ "${ACTUAL_TREE}" == "${TARGET_TREE}" ]] || fail \
	"wrong patched tree: expected ${TARGET_TREE}, got ${ACTUAL_TREE}"

HEAD_COMMIT="$(git -C "${PX4_ROOT}" rev-parse HEAD)"
HEAD_TREE="$(git -C "${PX4_ROOT}" rev-parse 'HEAD^{tree}')"

if [[ "${HEAD_COMMIT}" != "${BASE_COMMIT}" && "${HEAD_TREE}" != "${TARGET_TREE}" ]]; then
	fail "HEAD is neither the official base nor a commit of the verified target tree"
fi

if git -C "${PX4_ROOT}" ls-files --error-unmatch \
	src/modules/mc_nn_control/teacher30_actor_weights.hpp >/dev/null 2>&1; then
	fail "generated Actor header must not be tracked"
fi

git -C "${PX4_ROOT}" check-ignore --no-index -q \
	src/modules/mc_nn_control/teacher30_actor_weights.hpp \
	|| fail "generated Actor header is not ignored"
git -C "${PX4_ROOT}" check-ignore --no-index -q \
	local_models/teacher30/f2/model.zip \
	|| fail "local_models is not ignored"

for required_path in \
	Tools/teacher30/export_f2_actor.py \
	Tools/teacher30/test_f2_actor_parity.py \
	src/modules/mc_nn_control/teacher30_actor.hpp \
	src/modules/mc_nn_control/teacher30_reference.hpp \
	src/modules/mc_nn_control/teacher30_x500_adapter.cpp; do
	[[ -f "${PX4_ROOT}/${required_path}" ]] || fail "missing patched file: ${required_path}"
done

printf 'PASS Teacher30 integration tree verification\n'
printf 'target_tree=%s\n' "${ACTUAL_TREE}"
printf 'model-derived weights tracked=no\n'
printf 'Next gates: explicit model export, 10,000-vector parity, PX4 build, Gazebo run.\n'
