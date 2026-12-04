# Safety Performance Envelope와 GPR 기반 효율적 테스트

## 평가 지표 (Evaluation Metrics)

두 지표 모두 Simulink(`gp_matlab/data_collection.slx`)에서 Δt = 0.01 s,
moving-average window N<sub>w</sub> = 50 samples (0.5 s)로, 바람 주입 시점부터
시나리오 끝까지 계산합니다.

### Tracking error

*e(k) = ‖p<sub>r</sub>(k) − p(k)‖* 이고, *e<sub>max</sub>* 는 그 moving average의
최댓값입니다. **성능(performance)** 을 나타냅니다.

### Feasibly Controllable Metric (FCM)

FCM은 van Beers et al. (ICRA 2024)을 따르며 **제어 가능성(controllability)** 을 나타냅니다.

1. 회전 동역학을 측정 motor speed를 입력으로 하는 incremental form으로 쓰고, 측정
   응답과 예측 응답의 상관관계로 correction factor *M<sub>k</sub>* 를 구합니다.
2. Model mismatch *e<sub>m</sub>* 를 보정하는 데 필요한 입력 변화는
   *Δu<sub>c</sub> = (B<sub>Ω</sub>M<sub>k</sub>)<sup>−1</sup> e<sub>m</sub>* 입니다.
3. 사용 가능한 margin *Δu<sub>max</sub>* 는 motor time constant 한 번 안에 모터가 더
   빨라지거나 느려질 수 있는 양입니다.
4. Controllability matrix가 full rank이고 |*Δu<sub>c</sub>*| ≤ *Δu<sub>max</sub>* 이면
   **FCM(k) = 1**, 아니면 0입니다.

FCM<sub>min</sub> 은 FCM moving average의 최솟값입니다.

### Loss of control (LOC)

<table>
  <tr>
    <td width="50%"><img src="../assets/images/thesis-loc-attitude-saturation.png" width="100%" alt="Vehicle pushed away by wind under attitude saturation"></td>
    <td width="50%"><img src="../assets/images/thesis-loc-position-deviation.png" width="100%" alt="Position deviation beyond the allowable range"></td>
  </tr>
</table>

기체는 control margin이 남아 있어도, attitude나 velocity 제한 때문에 위치를 유지하지
못하고 바람에 밀려날 수 있습니다. 그래서 position error가 한 번이라도
δ<sub>e</sub> = 10 m를 넘으면 LOC로 판단하고 FCM<sub>min</sub> = 0,
*e<sub>max</sub>* = 10 m로 기록합니다.

## Safety Performance Envelope (SPE)

<img src="../assets/images/thesis-spe-concept.png" width="100%" alt="SPE construction and analysis">

1. 운용 조건 grid를 정합니다. 여기서는 mean wind
   (*w̄<sub>x</sub>*, *w̄<sub>y</sub>*) ∈ [−20, 20] m/s, 1 m/s 간격 → 1,681 시나리오입니다.
2. 모든 시나리오를 실행하고 *e<sub>max</sub>* 와 FCM<sub>min</sub> 을 기록합니다.
3. 두 값을 더 촘촘한 grid로 interpolation하고 Gaussian filter로 smoothing합니다.
4. 3D envelope를 그립니다: **높이 = FCM<sub>min</sub> (안전성)**, **색 = *e<sub>max</sub>* (성능)**.
5. FCM<sub>min</sub> threshold τ로 잘라 운용 가능 영역(operable region), 그 면적 비율,
   영역 안의 *e<sub>max</sub>* 분포를 구합니다.

SPE는 hardware, controller, FTC, failure 조합 하나마다 하나씩 만듭니다.

## SPE 결과 (SPE Results)

Octo-H 20 m hover, turbulent wind (σ<sub>w</sub><sup>2</sup> = 5 m²/s²,
*w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s). (a) PID, (b) MPC.

### Nominal (고장 없음)

<img src="../assets/images/thesis-spe-nominal.png" width="100%" alt="SPE, nominal">
<img src="../assets/images/thesis-slice-nominal.png" width="100%" alt="SPE slices, nominal">

### Outer motor 1 & 5 고장 (without FTC)

<img src="../assets/images/thesis-spe-motor15-noftc.png" width="100%" alt="SPE, motors 1 and 5 failed without FTC">
<img src="../assets/images/thesis-slice-motor15-noftc.png" width="100%" alt="SPE slices, motors 1 and 5 failed without FTC">

### Outer motor 1 & 5 고장, PID with FTC

<img src="../assets/images/thesis-spe-motor15-ftc-pid.png" width="55%" alt="SPE, motors 1 and 5 failed, PID with FTC">
<img src="../assets/images/thesis-slice-motor15-ftc-pid.png" width="100%" alt="SPE slices, motors 1 and 5 failed, PID with FTC">

### Inner motor 7 & 8 고장

<img src="../assets/images/thesis-spe-motor78.png" width="100%" alt="SPE, motors 7 and 8 failed">
<img src="../assets/images/thesis-slice-motor78.png" width="100%" alt="SPE slices, motors 7 and 8 failed">

### 요약 (Summary)

| Case | Controller | LOC (1,681개 중) | 영역, FCM<sub>min</sub> ≥ 0.5 / 0.9 / 1.0 | 평균 *e<sub>max</sub>*, FCM<sub>min</sub> ≥ 0.5 → 1.0 | 최소 *e<sub>max</sub>* |
| --- | --- | --- | --- | --- | --- |
| Nominal | PID | 41 (2.4%) | 97.4% / 90.3% / 64.5% | 1.93 → 1.48 m | 0.28 m |
| Nominal | MPC | 40 (2.4%) | 98.0% / 95.1% / 72.8% | 3.47 → 2.98 m | 0.61 m |
| Motor 1 & 5, without FTC | PID | 1,515 (90.1%) | 9.8% / 4.0% / 0.6% | 4.88 → 2.80 m | 2.03 m |
| Motor 1 & 5, without FTC | MPC | 1,008 (60.0%) | 39.5% / 28.4% / 9.4% | 3.93 → 2.81 m | 2.22 m |
| Motor 1 & 5, with FTC | PID | 1,293 (76.9%) | 21.0% / 10.4% / 1.7% | 2.90 → 1.01 m | 0.82 m |
| Motor 7 & 8 | PID | 56 (3.3%) | 97.3% / 94.3% / 75.4% | 1.66 → 1.34 m | 0.25 m |
| Motor 7 & 8 | MPC | 60 (3.6%) | 97.1% / 94.6% / 84.8% | 3.51 → 3.18 m | 1.30 m |

- **Nominal**: 두 바람 성분이 모두 16 m/s 이상인 곳에서만 LOC가 발생합니다. Octo-H는
  기체가 길어 roll 제어력이 pitch보다 작기 때문에 FCM은 주로 crosswind(*w̄<sub>y</sub>*)에서
  떨어집니다. MPC는 모든 영역에서 error가 더 크고, PID는 강한 바람에서 FCM이 더 많이 떨어집니다.
- **Motor 1 & 5**: 안전 영역이 *w̄<sub>y</sub>* 방향으로는 대체로 대칭이지만
  *w̄<sub>x</sub>* 방향으로는 치우칩니다. MPC는 뒤에서 부는 바람에서 넓은 범위를 비행하고,
  PID는 앞에서 부는 바람의 좁은 범위에서만 비행합니다.
- **FTC (PID)**: LOC 시나리오가 222개 줄고, 영역이 주로 crosswind 쪽으로 넓어집니다.
  다만 영역 가장자리의 FCM<sub>min</sub> 은 약 0.3입니다.
- **Motor 7 & 8**: nominal과 비슷하며, 두 성분이 모두 15 m/s 이상인 곳에서만 LOC가
  발생합니다. Outer motor 고장이 inner motor 고장보다 훨씬 치명적입니다.

## GPR Surrogate와 UCB Adaptive Sampling

<img src="../assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">

### Surrogate model

- 입력: *c* = [*w̄<sub>x</sub>*, *w̄<sub>y</sub>*]. Hardware, controller, FTC, failure는 SPE마다
  고정이므로 GP 입력이 아닙니다.
- FCM<sub>min</sub> 과 *e<sub>max</sub>* 에 대해 각각 하나씩, **독립된 GPR 두 개**:
  *y(c) = h(c) + ε*, *h ~ GP(m, k)*. Gaussian noise *ε* 가 turbulence로 인한 실행 간
  편차를 흡수합니다.
- **Kernel: Matérn 3/2 ARD** (바람 성분마다 length scale 하나). LOC 경계 근처의 급격한
  변화와 기체의 비대칭성을 잘 다룹니다. Mean은 constant입니다.
- **Warm start**: 데이터가 추가될 때마다 mean, signal variance, length scale, noise를
  이전 추정값에서 시작해 marginal likelihood 최대화로 다시 추정합니다.
- 예측: posterior mean μ와 standard deviation σ (observation noise 제외).
  FCM<sub>min</sub> 예측값은 [0, 1]로 clip합니다.

### Adaptive sampling

아직 시뮬레이션하지 않은 시나리오에 대해 UCB acquisition *a(c) = μ(c) + κσ(c)* 를
계산하고, iteration마다 방향을 번갈아 바꿉니다.

| Iteration *t* | FCM<sub>min</sub> GPR (*a<sub>F</sub>*) | *e<sub>max</sub>* GPR (*a<sub>e</sub>*) |
| --- | --- | --- |
| 홀수 (risk) | (1 − μ<sub>F</sub>) + κσ<sub>F</sub> | μ<sub>e</sub> + κσ<sub>e</sub> |
| 짝수 (safe) | μ<sub>F</sub> + κσ<sub>F</sub> | −μ<sub>e</sub> + κσ<sub>e</sub> |

Iteration마다 *a<sub>F</sub>* 의 argmax를 고르고, 그 시나리오를 뺀 나머지에서
*a<sub>e</sub>* 의 argmax를 고릅니다. 그래서 iteration마다 SILS 실행이 두 개씩
추가됩니다 (공개 결과는 κ = 5).

### 절차 (Procedure)

1. Latin hypercube sampling으로 초기 시나리오 41개.
2. Adaptive iteration 100회 → 41 + 2·100 = **SILS 241회 (1,681개의 14.3%)**.
3. 최종 SPE는 1,681개 시나리오 전체에 대한 GPR predictive mean입니다.

Exhaustive ground truth는 검증(전체 시나리오에 대한 RMSE, MAE)에만 쓰고, 샘플 선택이나
종료 판단에는 쓰지 않습니다. 공개 스크립트는 선택된 시나리오의 결과를 exhaustive SILS
campaign에서 읽어 오므로, 스크립트를 실행할 때마다 전체 ground truth와 비교할 수
있습니다. [`PX4_testbed/gp_surrogate/`](../PX4_testbed/gp_surrogate/) 를 참고하세요.

### 결과 (Results)

<img src="../assets/images/thesis-gpr-gt-comparison.png" width="100%" alt="Ground truth vs GPR SPE">

Exhaustive ground truth(GT)로 만든 SPE와 *t* = 0 (41회), *t* = 100 (241회)의 GPR SPE
비교, PID/MPC × nominal/motor 1 & 5.

<img src="../assets/images/thesis-gpr-rmse-mae.png" width="100%" alt="GPR RMSE and MAE over iterations">

<img src="../assets/images/thesis-gpr-sampling-evolution.png" width="100%" alt="GPR predictive mean, uncertainty, and selected scenarios over iterations">

MPC, motor 1 & 5 고장 케이스에서 iteration에 따른 predictive mean과 uncertainty의
변화입니다. 원은 *a<sub>F</sub>*, 삼각형은 *a<sub>e</sub>* 로 선택된 시나리오이며,
risk와 safe 선택이 번갈아 나타납니다. *t* = 49에서 이미 예측이 ground truth와 비슷해지고,
최대 predictive σ는 *e<sub>max</sub>* 가 2.13 m → 0.64 m, FCM<sub>min</sub> 이 0.28 → 0.11로
줄어듭니다.

| Case | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 |
| --- | --- | --- |
| PID, nominal | 0.95 → 0.35 m | 0.17 → 0.09 |
| MPC, nominal | 0.59 → 0.22 m | 0.14 → 0.06 |
| PID, motor 1 & 5 | 1.06 → 0.94 m | 0.21 → 0.16 |
| MPC, motor 1 & 5 | 1.48 → 1.14 m | 0.23 → 0.19 |

최종 MAE: *e<sub>max</sub>* 0.11–0.54 m, FCM<sub>min</sub> 0.02–0.08.

| Method | 시뮬레이션 횟수 | 테스트 시간 (시나리오당 약 2분) |
| --- | --- | --- |
| Exhaustive SILS | 1,681 | 3,362 min (56.0 h) |
| GPR + UCB adaptive sampling | 241 | 482 min (8.0 h), **−85.7%** |

## Attainable Control Set (ACS)

<img src="../assets/images/attainable-control-set.png" width="100%" alt="Comparison of ACS in fault and normal state">

정상 상태와 고장 상태의 actuator 구성에서 사용할 수 있는 roll, pitch, yaw moment,
thrust 조합을 비교합니다. 결과 hull로 각 고장이 attainable control set을 어떻게 바꾸는지
볼 수 있습니다. 스크립트: `PX4_testbed/octocopter_matlab/octocopter_ACS/plot_ACS*.m`.
