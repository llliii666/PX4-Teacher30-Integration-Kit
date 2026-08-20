# Teacher30/F2 smoke-test evidence

This record describes the checks actually executed for the model-free
Teacher30/F2 integration release. It separates measurements from release-tree
identity and from conclusions that the available telemetry cannot establish.

## Release identity

| Item | Identity |
| --- | --- |
| Test date | 2026-08-20 |
| Official upstream base | PX4 `v1.18.0-beta1`, `fd132028513748238be1762e57893bbca9fcf179` |
| Gazebo runtime source commit | `e334fd9a73ed1e384bf0dc78738a68cdb822a018` |
| Final release source HEAD | `c082128344a949db31d2127dbdd2ac23af3e7906` |
| Verified patch target tree | `7b8ff06e2c8d590eb4baf49061ee57ceb36ce891` |
| Gazebo vehicle | unchanged stock `gz_x500` |
| ULog file name | `07_17_56.ulg` |
| ULog SHA-256 | `705d643d87b5f8de6cecde03e63ae73671d641ed7ed035b4f451431461b9a7b3` |
| ULog size | 26,607,183 bytes |
| Parser dropouts | 0 |

The run used the official base directly, without the separate scheduler and
lockstep changes from the teaching worktree. The ULog is a local, ignored
build artifact and is deliberately not included in this repository.

The ULog records runtime commit `e334fd9a...`. The later final release commit
changes documentation, attribution, ignored model packaging, and the
missing-weight CMake diagnostic; it does not change the exercised
flight-control implementation. The final release tree separately passed patch
replay, model parity, and clean builds. These are distinct gates: the final
tree is not presented as a second Gazebo flight.

## Checks that were actually executed

The native C++ Actor was compared with PyTorch on 10,000 deterministic
boundary, random, and nominal-hover observations. The result was:

```text
max_abs_error=8.40425491e-06
max_abs_error_limit=1e-05
result=PASS
```

Fresh official-base builds completed successfully for both:

- `make px4_sitl_neural`;
- the independent `px4_sitl_raptor` regression target.

The Gazebo run used the standard PX4 controller for takeoff and stabilization
near 1 m, then entered the dynamically registered Teacher30 external mode.
The ULog directly supports the following measurements:

- Teacher30 Active interval: `58.572 s`;
- initial fully centered interval: `37.800 s`;
- maximum horizontal radius in the first centered 10 s: `0.034686 m`;
- height throughout Active: `0.970814..1.017476 m`;
- heading-frame displacement during the positive pitch input: forward
  `+0.083310 m`;
- normal exit to Position mode, landing, and automatic disarm;
- no ULog parser dropouts.

The positive forward displacement establishes the sign of the tested pitch
path. It does not validate roll, collective/throttle, or yaw flight response.

## BRAKE-to-HOLD evidence

There is no separately logged CONTROL/BRAKE/HOLD mode field. The transition is
therefore inferred from the checked 30D observation contract, not presented as
an independently logged state flag:

- at `96.028 s`, the effective forward reference had returned to zero,
  forward speed was `+0.074531 m/s` (above the `0.05 m/s` capture threshold),
  and forward position error remained masked: BRAKE;
- at `96.076 s`, forward speed was `+0.056161 m/s` and position error remained
  masked: BRAKE;
- at `96.128 s`, forward speed was `+0.036066 m/s` (below the threshold) and
  forward position error became nonzero (`+0.0002313`): HOLD recapture under
  the implemented observation-mask contract.

The vehicle remained bounded after this inferred recapture and later exited
Teacher30 normally.

## Failsafe interpretation

The authoritative `vehicle_status.failsafe` field was never true: `0/118`
samples during Active and `0/238` samples over the complete log. This supports
the statement that PX4 did not **enter** failsafe during this run.

The headless test did record the raw requirement flag
`failsafe_flags.gcs_connection_lost=1`. The test configuration used
`NAV_DLL_ACT=0`, so that raw input/requirement flag did not cause an entered
PX4 failsafe. A raw failsafe-related flag and the authoritative entered
failsafe state are not interchangeable. This result is not evidence that all
individual failure conditions were absent or that fault handling was fully
tested.

## Logging-rate limitation

The logged `neural_control` debug topic contained 1,173 samples over the
Active interval, approximately 20 Hz because the logger downsamples it. That
logger sample rate does **not** prove or disprove a 100 Hz policy execution
rate.

The final module status reported 5,857 policy cycles over `58.572 s`, which is
consistent with the configured 100 Hz schedule. It is still not a wall-clock
deadline or worst-case execution-time benchmark, and unlogged intermediate
cycles cannot be reconstructed from the downsampled topic.

## Patch replay and evidence transfer

The release patch is pinned to the exact official base and its installer
accepts the result only when the staged Git tree is exactly:

```text
7b8ff06e2c8d590eb4baf49061ee57ceb36ce891
```

Reaching that tree establishes content identity for all tracked release files.
It does not constitute another build, another model-parity run, or another
Gazebo flight on the recipient's machine. Recipients must run the documented
export, parity, build, and smoke procedure in their own environment before
treating their local installation as runtime-verified.

Within this recorded SITL path, the official base worked without the teaching
worktree's extra lockstep fixes. This shows those fixes were not required for
the demonstrated Teacher30/stock-x500 smoke path; it does not establish
equivalence for every host load, simulator timing condition, PX4 mode, or
hardware target.

## Deliberate `NOT RUN` boundaries

This release does not claim executed evidence for:

- roll, collective/throttle, or yaw flight acceptance;
- real Gazebo post-dynamics rotor-joint feedback;
- a custom SDF matching the training vehicle;
- a complete stale-input, NaN, deadline, mode-conflict, or other fault-injection
  campaign;
- HITL, real hardware, real-flight safety, or Sim2Real validity.

The stock-x500 wrench adapter remains a near-hover acceleration-equivalence
prototype, not an exact physical replica of the training vehicle.
