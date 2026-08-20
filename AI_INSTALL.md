# AI operator contract: Teacher30/F2 PX4 SITL

This file is a strict, copy-ready contract for an AI coding agent. Human users
should follow [README.md](README.md) or [README.zh-CN.md](README.zh-CN.md).

## Human-supplied inputs

The human must supply all four values explicitly:

```text
KIT_ROOT=<absolute path to PX4-Teacher30-Integration-Kit>
PX4_ROOT=<absolute path to the official PX4 checkout>
PYTHON_WITH_TORCH=<absolute path to a PyTorch-capable Python executable>
MODEL_ZIP=<absolute path to the selected F2 ZIP>
```

If any value is missing, stop and request it. Do not infer it.

## Non-negotiable rules

1. Do not search the filesystem for checkpoints.
2. Do not use globs, sort by modification time, or select the newest ZIP.
3. Do not download a model or substitute a similarly named checkpoint.
4. Do not extract or copy `policy.pth` into the PX4 source tree.
5. Do not edit expected hashes, tensor names/shapes, the 30D observation
   contract, action order, vehicle constants, golden vector, or the `1e-5`
   parity threshold.
6. Stop on any upstream commit, patch, archive, tensor, Actor, golden-vector,
   target-tree, or parity mismatch.
7. Apply PX4 changes only through `scripts/apply.sh`; do not reproduce the
   integration with ad-hoc `sed`, file overwrite, or AI-generated edits.
8. The only model-derived PX4 file that may be generated is
   `src/modules/mc_nn_control/teacher30_actor_weights.hpp`.
9. Prove that the generated header and `local_models/` are Git-ignored and are
   not staged or tracked.
10. Report patch verification, model export/parity, build, and Gazebo flight
    as separate gates. An unexecuted gate is `NOT RUN`, never an inferred PASS.
11. Do not arm, take off, switch to Teacher30, send manual-control input, land,
    push Git history, or operate real hardware without explicit human
    authorization for that action.
12. Do not claim HITL, hardware safety, real-flight safety, or Sim2Real.

## Installation procedure

Run only after resolving the four explicit paths. The PX4 setup script does
not install PyTorch, so verify the supplied interpreter instead of falling
back to another `python3`:

```sh
test "$(git -C "$PX4_ROOT" rev-parse HEAD)" = \
  fd132028513748238be1762e57893bbca9fcf179
test -x "$PYTHON_WITH_TORCH"
"$PYTHON_WITH_TORCH" -c \
  'import torch, numpy; print(torch.__version__, numpy.__version__)'

CURRENT_BRANCH="$(git -C "$PX4_ROOT" symbolic-ref --short -q HEAD || true)"
case "$CURRENT_BRANCH" in
  "") git -C "$PX4_ROOT" switch -c teacher30-f2 ;;
  teacher30-f2) ;;
  *) printf 'Stop: use a dedicated teacher30-f2 branch, current=%s\n' \
       "$CURRENT_BRANCH" >&2; exit 1 ;;
esac

"$KIT_ROOT/scripts/apply.sh" --px4 "$PX4_ROOT"
"$KIT_ROOT/scripts/verify.sh" --px4 "$PX4_ROOT"

git -C "$PX4_ROOT" submodule update --init --recursive

cd "$PX4_ROOT"
"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP"
"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP" --check
"$PYTHON_WITH_TORCH" Tools/teacher30/test_f2_actor_parity.py "$MODEL_ZIP"

git check-ignore -v \
  src/modules/mc_nn_control/teacher30_actor_weights.hpp
git status --short

make px4_sitl_neural
```

If the user explicitly authorizes Gazebo startup:

```sh
make px4_sitl_neural gz_x500
```

Without `HEADLESS=1`, Gazebo should open its GUI. Starting Gazebo is not
authorization to arm, take off, or change flight modes.

## Expected immutable identities

```text
PX4 base commit:
fd132028513748238be1762e57893bbca9fcf179

patched target tree:
7b8ff06e2c8d590eb4baf49061ee57ceb36ce891

integration patch SHA-256:
920f2973f478f897c298fbc2d440d529bfd901b1c86acbec7c019131f56accef

F2 ZIP SHA-256:
239ebd00a31ea67865ec47167cb6d208efa431351b0fdcd8026adb168be5c19f

root policy.pth SHA-256:
56efd92de1473af9fbc6c8b390a5c4837c8ea396aa04368a1481d3d47f8f1f53

canonical Actor SHA-256:
5632880d34a0dbf19f648a7e094f53b9c1c422773be478f5f2b457b8e0117533
```

## Required report

```text
[ ] KIT_ROOT supplied explicitly
[ ] PX4_ROOT supplied explicitly
[ ] PYTHON_WITH_TORCH supplied explicitly and imports PyTorch/NumPy
[ ] MODEL_ZIP supplied explicitly
[ ] PX4 work occurs on dedicated branch teacher30-f2
[ ] PX4 base commit matches
[ ] patch SHA and preview target tree match
[ ] patched PX4 tree matches
[ ] root policy.pth and exactly six Actor tensors accepted
[ ] generated Actor header is ignored and untracked
[ ] 10,000-vector max_abs_error <= 1e-5
[ ] px4_sitl_neural build passes
[ ] mc_nn_control status reports Actor self-test PASS
[ ] standard-controller hover passes or NOT RUN
[ ] Teacher30 active=yes, failed=no or NOT RUN
[ ] centered HOLD and small pitch pass or NOT RUN
[ ] no entered PX4 failsafe and no demonstrated-range saturation or NOT RUN
[ ] normal Position-mode exit and landing pass or NOT RUN
[ ] HITL = NOT RUN
[ ] real hardware = NOT RUN
[ ] Sim2Real = NOT RUN
```

Build success alone is not Active control. A running module alone is not a
flight result. Logger sample rate must not be reported as the 100 Hz control
schedule.
