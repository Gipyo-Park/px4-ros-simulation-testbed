# GPR Surrogate and UCB Adaptive Sampling

MATLAB implementation of the efficient testing strategy: two Gaussian-process
regressions (FCM<sub>min</sub> and *e<sub>max</sub>*) with a **Matérn 3/2 ARD
kernel** and **warm-start** hyperparameter refitting, driven by alternating
risk/safe UCB adaptive sampling over the 41 × 41 mean-wind grid. The method is
described in [`docs/performance-evaluation.md`](../../docs/performance-evaluation.md).

<img src="../../assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">

## Contents

```text
gp_surrogate/
├── surrogate_comparison_saturated_xyz_alternating_ucb_scale.m   # main script
├── data/<case>/
│   ├── <case>_spe_dataset.mat     # SILS results on the 41 x 41 wind grid
│   ├── progress_ledger.csv        # one row per SILS scenario
│   └── config_snapshot.txt        # campaign settings
└── results/<case>/
    ├── <case>_gp_matern32_warmstart.mat
    ├── learning_summary.csv
    ├── sampling_history.csv
    ├── training_dataset.csv
    └── parameter_history.csv
```

| `<case>` | Controller | Failure | FTC |
| --- | --- | --- | --- |
| `pid_nominal` | PID (PX4) | none | — |
| `pid_motor15_noftc` | PID | motors 1 & 5 | off |
| `pid_motor15_ftc` | PID | motors 1 & 5 | on |
| `pid_motor78` | PID | motors 7 & 8 | off |
| `mpc_nominal` | MPC (airo) | none | — |
| `mpc_motor15_noftc` | MPC | motors 1 & 5 | off |
| `mpc_motor78` | MPC | motors 7 & 8 | off |

All cases: hover at 20 m, turbulent wind ("Normal Max5 Var5": σ<sub>w</sub><sup>2</sup> = 5 m²/s²,
*w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s), mean wind −20…20 m/s in 1 m/s
steps, moving-average window 50 samples.

## SPE Datasets (`data/`)

Each `<case>_spe_dataset.mat` holds the results of the 1,681 SILS scenarios of
one configuration. The per-time-step logs of the original campaign are not
included; only the per-scenario results and settings are kept.

| Variable | Content |
| --- | --- |
| `heatmap_mat_format_min_avg_array_FCM_saturated_original` | **FCM<sub>min</sub>** per scenario (41 × 41), used by the GPR |
| `heatmap_mat_format_max_avg_xyz_error_original` | **e<sub>max</sub>** (max moving-average 3D position error, m), used by the GPR |
| `heatmap_mat_format_*` | Other per-scenario metrics on the same grid: max x/y/z/xy errors, end-step errors, max roll/pitch, FCM variants, free control margins per channel, LOC-related counters (`n_FCM0`, `escape_time_10m`, `frac_outside_10m`, …). The GPR uses the `_original` variants |
| `cell_format` | Grid convention: row = wind X, column = wind Y |
| `wind_lower`, `wind_upper`, `increment`, `num_x`, `num_y` | Wind grid definition |
| `wind_type_str`, `wind_type_toggle`, `default_Normal_Max`, `default_Normal_Var` | Wind type and turbulence settings |
| `gt_fault_`, `motor_failure_number*`, `FTC_toggle`, `ftc_status_str` | Failure configuration |
| `ctrl_str`, `val_controller_type`, `val_use_attitude`, `att_str` | Controller (`px4_internal` = PID, `airo_mpc` = MPC) |
| `window_size`, `sils_scenario_str`, `total_simulations`, `executed_mask` | Evaluation settings and completed scenarios |
| `rotors`, `number_of_rotors`, `omega_max`, `total_mass`, `total_I*`, `g` | Vehicle parameters used in the FCM |

`progress_ledger.csv` lists `wind_x, wind_y, min_avg_FCM_saturated, max_avg_xyz_error`
for each scenario, in the order the campaign ran them. The stored error is not
capped; the script caps it at 10 m (LOC encoding) before training.

## Running the Script

Requirements: MATLAB R2022a or later (tested with R2024a), Statistics and
Machine Learning Toolbox (`fitrgp`, `lhsdesign`), Image Processing Toolbox
(`imgaussfilt`).

1. Open `surrogate_comparison_saturated_xyz_alternating_ucb_scale.m`.
2. Leave `experimentSettings.matFile = ""` to choose a dataset in a dialog, or
   set it to a `data/<case>/<case>_spe_dataset.mat` path.
3. Run. Results are written to `surrogate_comparison_results/<timestamp>_.../`
   next to the script.

Main settings (section 1 of the script):

| Setting | Default | Meaning |
| --- | --- | --- |
| `initialDesignMethod`, `initialSampleCount` | `"LHS"`, 41 | Initial design |
| `maximumAdaptiveIterations` | 100 | Iterations *T*; 2 scenarios per iteration |
| `ucbKappa` | 5 | κ in μ + κσ |
| `randomSeed` | 7 | Seed for the initial design |
| `xyzErrorThreshold_m` | 10 | *e<sub>max</sub>* cap (LOC threshold) |
| `methodsToRun` | `"Matern 3-2 warm-start refit"` | Kernel/training variant |

### How a scenario is evaluated

The script selects scenarios exactly as in the adaptive testing loop: it never
uses the ground truth to choose a sample or to stop. When a scenario is
selected, its SILS outcome is taken from the dataset of the exhaustive SILS
campaign instead of launching a new simulation
(`observe_saved_simulation_results`). The full dataset is then used to compute
the RMSE and MAE of the GPR prediction at every iteration, which makes the
surrogate directly comparable with the exhaustive SPE.

To drive live simulations instead, replace `observe_saved_simulation_results`
with a call that runs the SILS scenario through the automation scripts.

### Model details

- `fitrgp` with `KernelFunction = 'ardmatern32'`, `BasisFunction = 'constant'`,
  `FitMethod = 'exact'`, `Standardize = true`.
- **Warm start**: at each iteration the kernel parameters and noise σ of the
  previous model are converted to the standardized scale and passed as the
  initial values of the new fit.
- FCM predictions are clipped to [0, 1]; σ excludes the observation noise.
- UCB: odd iterations take the risk direction (low FCM, high error), even
  iterations the safe direction; the *e<sub>max</sub>* pick excludes the FCM pick.

## GPR Results (`results/`)

The released results were produced with the default settings (LHS 41, 100
iterations, κ = 5, seed 7).

| `<case>` | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 | Final MAE *e<sub>max</sub>* / FCM<sub>min</sub> |
| --- | --- | --- | --- |
| `pid_nominal` | 0.95 → 0.35 m | 0.17 → 0.09 | 0.16 m / 0.03 |
| `pid_motor15_noftc` | 1.06 → 0.94 m | 0.21 → 0.16 | 0.38 m / 0.06 |
| `pid_motor15_ftc` | 2.05 → 1.45 m | 0.26 → 0.20 | 0.71 m / 0.08 |
| `pid_motor78` | 1.26 → 0.63 m | 0.19 → 0.09 | 0.29 m / 0.03 |
| `mpc_nominal` | 0.59 → 0.22 m | 0.14 → 0.06 | 0.11 m / 0.02 |
| `mpc_motor15_noftc` | 1.48 → 1.14 m | 0.23 → 0.19 | 0.54 m / 0.08 |
| `mpc_motor78` | 0.74 → 0.30 m | 0.19 → 0.07 | 0.14 m / 0.02 |

| File | Content |
| --- | --- |
| `<case>_gp_matern32_warmstart.mat` | `experimentSettings`, `parameterSpace`, `groundTruthDataset`, `initialDesign`, `initialTraining`, `comparisonSummary`, and `comparisonResults` (trained GPR models, prediction maps, per-iteration learning history) |
| `learning_summary.csv` | RMSE/MAE (all and unseen scenarios) and maximum σ per iteration |
| `sampling_history.csv` | Iteration, scenario index, wind, and selection reason of every simulated scenario |
| `training_dataset.csv` | Training data (wind, FCM<sub>min</sub>, *e<sub>max</sub>*) after the last iteration |
| `parameter_history.csv` | Kernel hyperparameters of both GPRs per iteration |
