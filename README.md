# PX4 Teacher30/F2 Integration Kit

[简体中文](README.zh-CN.md) · [AI installation contract](AI_INSTALL.md) ·
[Release manifest](manifest/release.json) · [Executed evidence](evidence/SMOKE_EVIDENCE.md)

This lightweight repository contains **only the verified Teacher30/F2 changes
for PX4**, not a second copy of PX4 and not the model weights. It applies one
content-verified patch to the exact official PX4 `v1.18.0-beta1` source tree.

> [!WARNING]
> This release is for PX4 SITL with Gazebo's stock `gz_x500` only. It is not
> validated for HITL, real aircraft, or Sim2Real use.

## What goes where

Keep the integration kit, PX4, and checkpoint separate. A recommended layout
is:

```text
<workspace>/
├── teacher30-kit/                 # this small GitHub repository
├── PX4-Teacher30/                 # official PX4, then patched here
└── checkpoints/
    └── teacher30-f2.zip           # your explicit external model ZIP
```

After patching, all integration source files live inside `PX4-Teacher30/` in
their correct PX4 paths. The model ZIP remains outside PX4, or optionally under
PX4's ignored `local_models/` directory. It is never copied into this kit.

## Five-step installation

### 1. Clone the exact official PX4 release

```sh
cd <workspace>

git clone \
  --branch v1.18.0-beta1 \
  --single-branch \
  --depth 1 \
  https://github.com/PX4/PX4-Autopilot.git \
  PX4-Teacher30
```

The required upstream commit is:

```text
fd132028513748238be1762e57893bbca9fcf179
```

Do not use another tag, branch, or newer `main`. The installer rejects a
different commit even when Git might otherwise apply the text patch.

### 2. Clone this integration kit beside PX4

```sh
git clone \
  https://github.com/llliii666/PX4-Teacher30-Integration-Kit.git \
  teacher30-kit
```

Your workspace should now contain sibling directories `PX4-Teacher30/` and
`teacher30-kit/`.

### 3. Create a PX4 development branch and apply the patch

```sh
cd <workspace>/PX4-Teacher30
git switch -c teacher30-f2

../teacher30-kit/scripts/apply.sh --px4 "$PWD"
../teacher30-kit/scripts/verify.sh --px4 "$PWD"
```

`apply.sh` verifies all of the following **before** changing the real PX4
worktree:

- the supplied directory is the PX4 repository root;
- `HEAD` is exactly the official commit above;
- tracked, staged, and untracked state is completely clean;
- no merge/rebase/cherry-pick operation is unfinished;
- the patch SHA-256 is correct;
- the patch applies without whitespace errors;
- a temporary-index preview produces the verified target Git tree.

It then applies the patch with `git apply --index`. Changes are staged for
review but are not committed, so no Git name/email configuration is required.
The expected result is:

```text
target tree: 7b8ff06e2c8d590eb4baf49061ee57ceb36ce891
```

Inspect the result if desired:

```sh
git diff --cached --stat
git diff --cached
```

### 4. Initialize the official PX4 submodules

```sh
git submodule update --init --recursive
```

The Teacher30 patch does not change `.gitmodules` or any submodule gitlink. In
particular, it reuses the official Gazebo models revision; the kit does not
redistribute Gazebo model content.

Install the normal PX4 Ubuntu SITL dependencies now if this is a new build
environment:

```sh
bash Tools/setup/ubuntu.sh --no-nuttx
```

### 5. Select and export the model explicitly

The kit and patch contain no ZIP, `policy.pth`, critic, optimizer, or generated
Actor weights. Nothing searches your filesystem or chooses the newest model.

The PX4 setup script does not install PyTorch. Choose a dedicated Python that
can import PyTorch and NumPy; the archive records Python `3.10.12`,
Stable-Baselines3 `2.7.0`, PyTorch `2.5.1+cu121`, and NumPy `2.2.6`. Follow the
[official PyTorch environment instructions](https://pytorch.org/get-started/locally/)
when creating a new environment. This kit never installs Python packages
automatically.

Set both the interpreter and exact checkpoint explicitly:

```sh
cd <workspace>/PX4-Teacher30
PYTHON_WITH_TORCH='/absolute/path/to/python'
MODEL_ZIP='/absolute/path/to/your/selected-model.zip'

sha256sum "$MODEL_ZIP"
"$PYTHON_WITH_TORCH" -c \
  'import torch, numpy; print(torch.__version__, numpy.__version__)'

"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP"
"$PYTHON_WITH_TORCH" Tools/teacher30/export_f2_actor.py "$MODEL_ZIP" --check
"$PYTHON_WITH_TORCH" Tools/teacher30/test_f2_actor_parity.py "$MODEL_ZIP"
```

The ZIP filename and directory may be different. Its bytes must match the
currently supported F2 archive:

```text
ZIP SHA-256:
239ebd00a31ea67865ec47167cb6d208efa431351b0fdcd8026adb168be5c19f

root policy.pth SHA-256:
56efd92de1473af9fbc6c8b390a5c4837c8ea396aa04368a1481d3d47f8f1f53

canonical Actor SHA-256:
5632880d34a0dbf19f648a7e094f53b9c1c422773be478f5f2b457b8e0117533
```

### Do I need to unzip the model?

No. The exporter reads the single root `policy.pth` directly from the ZIP into
memory and uses CPU `torch.load(..., weights_only=True)`. It never extracts the
archive to disk.

The only generated build input is:

```text
<workspace>/PX4-Teacher30/src/modules/mc_nn_control/teacher30_actor_weights.hpp
```

That file is ignored by the patched PX4 repository and must not be committed.
There is no supported location for a manually extracted `policy.pth`; copying
it into `src/` will not work. Repacking the ZIP changes its archive hash and is
rejected.

If you prefer to keep model files inside the PX4 directory, use the ignored
convention explicitly:

```sh
mkdir -p local_models/teacher30/f2
cp "$MODEL_ZIP" local_models/teacher30/f2/model.zip
MODEL_ZIP="$PWD/local_models/teacher30/f2/model.zip"
```

## Build and launch Gazebo

Build only:

```sh
make px4_sitl_neural
```

For the normal Gazebo graphical interface, optionally open QGroundControl
first, then run:

```sh
make px4_sitl_neural gz_x500
```

Yes: because `HEADLESS=1` is omitted, Gazebo opens with its GUI. For a no-GUI
run:

```sh
HEADLESS=1 make px4_sitl_neural gz_x500
```

On WSL, if a compile command contains a Windows path such as
`/mnt/.../Anaconda/Library/include`, use Linux build tools explicitly:

```sh
env -u CMAKE_PREFIX_PATH -u CONDA_PREFIX \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  make px4_sitl_neural gz_x500
```

Use a PyTorch-capable Python explicitly for model export; do not add Windows
Anaconda back into the CMake build environment.

## Run the small Teacher30 demonstration

Take off with the standard PX4 controller:

```sh
commander takeoff
mc_nn_control status
```

Wait for a stable hover near 1 m. Status prints the dynamically allocated
Teacher30 command, for example:

```text
Teacher30 mode: commander mode ext1 (...)
```

Use the actual `extN` printed by your run; do not hard-code `ext1`:

```sh
commander mode extN
```

With a valid centered QGroundControl joystick, keep all controls centered for
at least 10 seconds and then use only a small pitch input. A centered throttle
axis is required for this first prototype.

Without a joystick, start the deterministic input sender in another terminal
before takeoff:

```sh
cd <workspace>/PX4-Teacher30
python3 Tools/teacher30/send_pitch_pulse.py --lead-in 60
```

The sender provides centered manual input, one small `+0.2` pitch pulse, and
then centered input until `Ctrl-C`. It does not arm, take off, change modes,
land, or disarm. This repository does not provide a keyboard-flight mapping.
If preparation takes longer than 60 seconds, stop and restart the sender
instead of entering Teacher30 after the pulse has passed.

Normal exit and landing:

```sh
commander mode posctl
commander land
```

## What the patch changes

The single patch represents 26 tracked PX4 files, with 4,480 insertions and
694 deletions. Its SHA-256 is:

```text
920f2973f478f897c298fbc2d440d529bfd901b1c86acbec7c019131f56accef
```

Important placement inside the patched PX4 tree:

| PX4 path | Purpose |
| --- | --- |
| `src/modules/mc_nn_control/` | Native Actor, 30D reference, x500 adapter, PX4 mode shell |
| `Tools/teacher30/` | Exporter, parity test, demo sender, detailed documentation |
| `msg/NeuralControl.msg` | 30D observation and 4D Actor debug telemetry |
| `README.md`, `README.zh-CN.md` | Integrated-tree user entry points |
| `.gitignore` | Excludes local models and generated Actor header |

The patch reuses PX4's external mode, `Sticks`, WorkQueue,
`DirectActuators`, `ActuatorMotors`, Gazebo bridge, and stock x500. It does not
modify `mc_raptor`, add a custom SDF, or add a Gazebo plugin.

You may inspect the complete file list and provenance in
[`manifest/release.json`](manifest/release.json), or inspect the patch before
applying it:

```sh
git apply --stat ../teacher30-kit/patches/teacher30-f2-v0.1.0.patch
```

## Current model limitation

This is not yet a generic checkpoint loader. The exporter accepts only the
exact F2 safe Actor documented in [`models/f2-safe.json`](models/f2-safe.json).
A different training stage needs its own reviewed model manifest, observation
and action contract audit, 10,000-vector parity run, build, and Gazebo evidence.
An AI must not make another ZIP pass by editing expected hashes or selecting a
similarly named file.

## Verified result

The final patch target tree was replayed and built from the official PX4 base.
Its flight-control implementation was flown in Gazebo on 2026-08-20 at runtime
commit `e334fd9a73ed1e384bf0dc78738a68cdb822a018`; the later release commit
`c082128344a949db31d2127dbdd2ac23af3e7906` changes documentation, attribution,
model-free packaging, and the missing-weight build diagnostic, not the tested
control path:

- 10,000-vector PyTorch/C++ parity: PASS, max error `8.40425491e-06`;
- clean `px4_sitl_neural` build: PASS;
- independent `px4_sitl_raptor` regression build: PASS;
- standard takeoff to approximately 1 m: PASS;
- Teacher30 Active for `58.572 s`: PASS;
- initial centered window `37.800 s`: PASS;
- first 10 s maximum horizontal radius `0.034686 m`;
- active height `0.970814..1.017476 m`;
- positive pitch direction and BRAKE-to-HOLD return: PASS;
- entered PX4 failsafe samples: `0`;
- normal Position exit, landing, and automatic disarm: PASS.

See [`evidence/SMOKE_EVIDENCE.md`](evidence/SMOKE_EVIDENCE.md) for exact ULog
identity and evidence boundaries.

## AI-assisted installation

Give an AI agent four explicit paths:

```text
KIT_ROOT=<absolute path to this repository>
PX4_ROOT=<absolute path to the clean official PX4 checkout>
PYTHON_WITH_TORCH=<absolute path to a PyTorch-capable Python>
MODEL_ZIP=<absolute path to the selected F2 ZIP>
```

Then give it [`AI_INSTALL.md`](AI_INSTALL.md). The contract forbids filesystem
checkpoint searches, automatic model selection, hash weakening, manual
`policy.pth` extraction, unapproved flight actions, and claiming unexecuted
tests as PASS.

## Safety and `NOT RUN` boundaries

The first release deliberately does not establish:

- roll, collective/throttle, or yaw flight acceptance;
- real Gazebo post-dynamics rotor joint feedback;
- a custom SDF matching the training vehicle;
- a complete fault-injection campaign;
- HITL, real hardware, real-flight safety, or Sim2Real validity.

The stock x500 adapter is a near-hover acceleration-equivalence prototype, not
an exact physical replica of the training vehicle.

## License and attribution

The integration kit and patch use the [BSD 3-Clause License](LICENSE). The
patch applies to the separately obtained official PX4 source; see
[`UPSTREAM.md`](UPSTREAM.md) for the pinned upstream provenance. The Teacher30
model ZIP and generated Actor weights are not distributed here.
