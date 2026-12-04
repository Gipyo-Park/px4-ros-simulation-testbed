# GPR Surrogate와 UCB Adaptive Sampling

효율적 테스트 전략의 MATLAB 구현입니다. FCM<sub>min</sub> 과 *e<sub>max</sub>* 에 대한
GPR 두 개를 **Matérn 3/2 ARD kernel** 과 **warm start** hyperparameter 재추정으로 학습하고,
41 × 41 mean-wind grid 위에서 risk/safe를 번갈아 고르는 UCB adaptive sampling으로
시나리오를 선택합니다. 방법은
[`docs/performance-evaluation.md`](../../docs/performance-evaluation.md) 에 설명되어 있습니다.

<img src="../../assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">

## 구성 (Contents)

```text
gp_surrogate/
├── surrogate_comparison_saturated_xyz_alternating_ucb_scale.m   # 메인 스크립트
├── data/<case>/
│   ├── <case>_spe_dataset.mat     # 41 x 41 wind grid의 SILS 결과
│   ├── progress_ledger.csv        # SILS 시나리오마다 한 줄
│   └── config_snapshot.txt        # campaign 설정
└── results/<case>/
    ├── <case>_gp_matern32_warmstart.mat
    ├── learning_summary.csv
    ├── sampling_history.csv
    ├── training_dataset.csv
    └── parameter_history.csv
```

| `<case>` | Controller | Failure | FTC |
| --- | --- | --- | --- |
| `pid_nominal` | PID (PX4) | 없음 | — |
| `pid_motor15_noftc` | PID | 모터 1 & 5 | off |
| `pid_motor15_ftc` | PID | 모터 1 & 5 | on |
| `pid_motor78` | PID | 모터 7 & 8 | off |
| `mpc_nominal` | MPC (airo) | 없음 | — |
| `mpc_motor15_noftc` | MPC | 모터 1 & 5 | off |
| `mpc_motor78` | MPC | 모터 7 & 8 | off |

모든 케이스 공통: 20 m hover, turbulent wind ("Normal Max5 Var5": σ<sub>w</sub><sup>2</sup> = 5 m²/s²,
*w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s), mean wind −20…20 m/s, 1 m/s 간격,
moving-average window 50 samples.

## SPE Dataset (`data/`)

각 `<case>_spe_dataset.mat` 에는 한 설정의 SILS 시나리오 1,681개 결과가 들어 있습니다.
원래 campaign의 time-step별 로그는 포함하지 않고, 시나리오별 결과와 설정만 남겼습니다.

| 변수 | 내용 |
| --- | --- |
| `heatmap_mat_format_min_avg_array_FCM_saturated_original` | 시나리오별 **FCM<sub>min</sub>** (41 × 41), GPR에 사용 |
| `heatmap_mat_format_max_avg_xyz_error_original` | **e<sub>max</sub>** (moving-average 3D position error 최댓값, m), GPR에 사용 |
| `heatmap_mat_format_*` | 같은 grid의 다른 시나리오별 지표: x/y/z/xy error 최댓값, 마지막 step error, roll/pitch 최댓값, FCM 변형, 채널별 free control margin, LOC 관련 counter (`n_FCM0`, `escape_time_10m`, `frac_outside_10m`, …). GPR은 `_original` 변형을 사용 |
| `cell_format` | Grid 규칙: row = wind X, column = wind Y |
| `wind_lower`, `wind_upper`, `increment`, `num_x`, `num_y` | Wind grid 정의 |
| `wind_type_str`, `wind_type_toggle`, `default_Normal_Max`, `default_Normal_Var` | Wind 종류와 turbulence 설정 |
| `gt_fault_`, `motor_failure_number*`, `FTC_toggle`, `ftc_status_str` | 고장 설정 |
| `ctrl_str`, `val_controller_type`, `val_use_attitude`, `att_str` | Controller (`px4_internal` = PID, `airo_mpc` = MPC) |
| `window_size`, `sils_scenario_str`, `total_simulations`, `executed_mask` | 평가 설정과 완료된 시나리오 |
| `rotors`, `number_of_rotors`, `omega_max`, `total_mass`, `total_I*`, `g` | FCM 계산에 쓰인 기체 parameter |

`progress_ledger.csv` 는 campaign 실행 순서대로 시나리오마다
`wind_x, wind_y, min_avg_FCM_saturated, max_avg_xyz_error` 를 기록합니다. 저장된 error는
상한이 없고, 스크립트가 학습 전에 10 m로 cap합니다 (LOC encoding).

## 스크립트 실행 (Running the Script)

필요 환경: MATLAB R2022a 이상 (R2024a에서 테스트), Statistics and Machine Learning
Toolbox (`fitrgp`, `lhsdesign`), Image Processing Toolbox (`imgaussfilt`).

1. `surrogate_comparison_saturated_xyz_alternating_ucb_scale.m` 을 엽니다.
2. `experimentSettings.matFile = ""` 로 두면 실행할 때 dataset을 고르는 창이 뜹니다.
   또는 `data/<case>/<case>_spe_dataset.mat` 경로를 직접 지정합니다.
3. 실행합니다. 결과는 스크립트 옆의 `surrogate_comparison_results/<timestamp>_.../` 에 저장됩니다.

주요 설정 (스크립트 section 1):

| 설정 | 기본값 | 의미 |
| --- | --- | --- |
| `initialDesignMethod`, `initialSampleCount` | `"LHS"`, 41 | Initial design |
| `maximumAdaptiveIterations` | 100 | Iteration 수 *T*, iteration마다 시나리오 2개 |
| `ucbKappa` | 5 | μ + κσ의 κ |
| `randomSeed` | 7 | Initial design의 seed |
| `xyzErrorThreshold_m` | 10 | *e<sub>max</sub>* cap (LOC threshold) |
| `methodsToRun` | `"Matern 3-2 warm-start refit"` | Kernel/학습 방식 |

### 시나리오 평가 방식 (How a scenario is evaluated)

스크립트는 adaptive testing loop와 똑같이 시나리오를 선택합니다. 샘플 선택이나 종료
판단에 ground truth를 쓰지 않습니다. 시나리오가 선택되면 새 시뮬레이션을 실행하는 대신
exhaustive SILS campaign dataset에서 그 시나리오의 결과를 가져옵니다
(`observe_saved_simulation_results`). 전체 dataset은 iteration마다 GPR 예측의 RMSE와
MAE를 계산하는 데 쓰이므로, surrogate를 exhaustive SPE와 바로 비교할 수 있습니다.

실제 시뮬레이션을 돌리려면 `observe_saved_simulation_results` 를 자동화 스크립트로
SILS 시나리오를 실행하는 호출로 바꾸면 됩니다.

### Model 세부 사항 (Model details)

- `fitrgp`, `KernelFunction = 'ardmatern32'`, `BasisFunction = 'constant'`,
  `FitMethod = 'exact'`, `Standardize = true`.
- **Warm start**: iteration마다 이전 model의 kernel parameter와 noise σ를 standardized
  scale로 변환해 새 fit의 초기값으로 넘깁니다.
- FCM 예측은 [0, 1]로 clip하고, σ에는 observation noise를 포함하지 않습니다.
- UCB: 홀수 iteration은 risk 방향(낮은 FCM, 큰 error), 짝수 iteration은 safe 방향을
  고릅니다. *e<sub>max</sub>* 선택에서는 FCM이 고른 시나리오를 제외합니다.

## GPR 결과 (`results/`)

공개 결과는 기본 설정(LHS 41, 100 iteration, κ = 5, seed 7)으로 만들었습니다.

| `<case>` | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 | 최종 MAE *e<sub>max</sub>* / FCM<sub>min</sub> |
| --- | --- | --- | --- |
| `pid_nominal` | 0.95 → 0.35 m | 0.17 → 0.09 | 0.16 m / 0.03 |
| `pid_motor15_noftc` | 1.06 → 0.94 m | 0.21 → 0.16 | 0.38 m / 0.06 |
| `pid_motor15_ftc` | 2.05 → 1.45 m | 0.26 → 0.20 | 0.71 m / 0.08 |
| `pid_motor78` | 1.26 → 0.63 m | 0.19 → 0.09 | 0.29 m / 0.03 |
| `mpc_nominal` | 0.59 → 0.22 m | 0.14 → 0.06 | 0.11 m / 0.02 |
| `mpc_motor15_noftc` | 1.48 → 1.14 m | 0.23 → 0.19 | 0.54 m / 0.08 |
| `mpc_motor78` | 0.74 → 0.30 m | 0.19 → 0.07 | 0.14 m / 0.02 |

| 파일 | 내용 |
| --- | --- |
| `<case>_gp_matern32_warmstart.mat` | `experimentSettings`, `parameterSpace`, `groundTruthDataset`, `initialDesign`, `initialTraining`, `comparisonSummary`, `comparisonResults` (학습된 GPR model, 예측 map, iteration별 학습 기록) |
| `learning_summary.csv` | Iteration별 RMSE/MAE (전체 및 미관측 시나리오)와 최대 σ |
| `sampling_history.csv` | 시뮬레이션한 모든 시나리오의 iteration, 시나리오 index, wind, 선택 이유 |
| `training_dataset.csv` | 마지막 iteration 후의 학습 데이터 (wind, FCM<sub>min</sub>, *e<sub>max</sub>*) |
| `parameter_history.csv` | Iteration별 두 GPR의 kernel hyperparameter |
