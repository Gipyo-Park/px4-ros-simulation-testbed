# PX4–ROS Simulation Testbed

> 모터 고장(motor failure)과 바람(wind) 조건에서 멀티로터의 비행 안전성을
> 포괄적이고 효율적으로 평가하기 위한 software-in-the-loop (SILS) 테스트베드입니다.
> **Safety Performance Envelope (SPE)** 와 **Gaussian Process Regression (GPR)
> surrogate + UCB adaptive sampling** 을 사용합니다.

이 저장소는 석사 학위논문 *"Comprehensive and Efficient Flight Safety Assessment
for Multirotors via Safety Performance Envelope"* (G. Park, UNIST)를 위해 개발한
PX4/Gazebo/ROS/MATLAB 테스트베드입니다. 비행 중인 PX4 기반 옥토콥터(Octo-H)에
모터 고장과 바람을 주입하고, 테스트 시나리오를 자동으로 실행한 뒤, 각 시나리오를
서로 보완적인 두 지표로 평가합니다.

- **Tracking error**: 성능(performance) 지표
- **Feasibly Controllable Metric (FCM)**: 제어 가능성/안전성(controllability/safety) 지표

## 주요 기능

- PX4 v1.14.0 기반 SILS에서 비행 중 **motor failure** 와 **wind** 주입
- Failure-aware control reallocation을 이용한 **Fault-Tolerant Control (FTC)** on/off
- 같은 기체에서 두 가지 position controller 비교: **PX4 PID** 와 **MPC** (ROS)
- 설정(configuration)마다 1,681개 wind scenario를 자동 실행하고 데이터 수집
- **Safety Performance Envelope**: FCM(높이)과 tracking error(색)로 만든 3D map
- **GPR surrogate + UCB adaptive sampling**: 1,681회 대신 241회 시뮬레이션으로 SPE 생성 (테스트 시간 −85.7%)
- 같은 소프트웨어 스택을 사용한 HIL 및 실내 비행 실험

## SILS 시스템 구조 (System Architecture)

<p align="center">
  <img src="./assets/images/thesis-sils-architecture.png" width="100%" alt="SILS architecture">
</p>

SILS 환경은 네 부분으로 구성됩니다.

| 구성 요소 | 구현 | 역할 |
| --- | --- | --- |
| Flight-control software | PX4 v1.14.0 (수정) + ROS controller | State estimation, control, control allocation, FTC |
| Physics simulation | Gazebo Classic (PX4 SITL plugin, 수정) | Octo-H 운동, 모터, 센서, 바람 |
| Communication middleware | MAVLink + ROS (MAVROS) | 고장/바람 명령, setpoint, state 전달 |
| Test management & evaluation | MATLAB/Simulink (+ 모니터링용 QGroundControl) | 시나리오 실행, tracking error 및 FCM 계산 |

PX4는 Gazebo로 motor command를 보내고, 시뮬레이션된 IMU/GPS 데이터를 받습니다.
추정된 state는 ROS controller와 MATLAB/Simulink로 전달되고, Simulink는 vehicle
state와 Gazebo가 보내는 motor speed로 tracking error와 FCM을 계산합니다.
PX4 펌웨어 자체가 loop 안에서 동작하므로 estimation, control, allocation이 실제
기체와 같은 방식으로 동작합니다.

<p align="center">
  <img src="./assets/images/integrated-sils-environment.png" width="100%" alt="Integrated SILS runtime environment">
</p>
<div align="center">

  #### 통합 SILS 실행 환경 (Integrated SILS runtime environment)

</div>

<p align="center">
  <img src="./assets/demos/sils-automation-demo_1_3_5_fault.gif" width="900" alt="Automated SILS execution">
</p>

### 기체 및 비행 제어 소프트웨어 (Vehicle & Flight-Control Software)

<table>
  <tr>
    <td width="28%" align="center">
      <img src="./assets/images/thesis-octo-h-motor-layout.png" width="100%" alt="Octo-H motor numbering">
    </td>
    <td width="72%" align="center">
      <img src="./assets/images/thesis-flight-control-structure.png" width="100%" alt="Flight-control software structure">
    </td>
  </tr>
  <tr>
    <td align="center"><b>Octo-H motor numbering</b></td>
    <td align="center"><b>Flight-control software structure</b></td>
  </tr>
</table>

Octo-H는 모터 8개가 기체 길이 방향으로 두 줄로 배치된 형태입니다. 모터
**1, 2, 4, 5** 는 **outer** motor (CG에서 x 방향으로 1.08 m), 모터
**3, 6, 7, 8** 은 **inner** motor (0.36 m)입니다.

- **Position controller** (상위 제어기), 아래 중 하나를 사용합니다.
  - **PID**: PX4 기본 cascaded position controller (결과 폴더 이름 `ctrl_px4_internal`).
  - **MPC**: ROS `airo_control_interface` 의 position MPC (acados). MAVROS를 통해
    collective thrust와 roll/pitch command를 PX4로 보냅니다
    (`controller_type: mpc`, `use_attitude_controller: false`; 결과 폴더 이름 `ctrl_airo_mpc`).
- **Attitude controller**: 모든 설정에서 PX4 기본 attitude controller를 사용합니다.
- **Control allocator** (하위 제어기): PX4의 pseudo-inverse allocation. FTC on/off를 선택할 수 있습니다.

## SILS 시나리오 주입 (Scenario Injection)

### 모터 고장 주입 (Motor Fault Injection)

<p align="center">
  <img src="./assets/images/thesis-motor-fault-injection.png" width="100%" alt="Motor fault injection path">
</p>

고장은 선택한 모터의 완전한 출력 상실(α<sub>i</sub> ∈ {0, 1})로 정의합니다.
ROS 쪽 failure injector가 고장 모터 번호를 MAVLink로 보내고(custom MAVROS plugin),
PX4는 이를 uORB로 publish하며, **control allocator** 가 고장 모터의 출력을 끊습니다.
기본 PX4 v1.14.0은 비행 중에 외부에서 고장 모터와 FTC 사용 여부를 함께 지정할 수
없기 때문에 MAVLink 처리부와 allocator를 수정했습니다.

- **Without FTC** (failure-unaware): nominal allocation matrix *B* 를 그대로 쓰고,
  고장 모터의 출력만 끊습니다.
- **With FTC** (failure-aware): 고장 모터의 column을 제거한
  *B<sub>f</sub> = B·diag(α)* 의 pseudo-inverse *B<sub>f</sub><sup>†</sup>* 로 command를
  다시 분배(reallocation)해서, 남은 정상 모터로 thrust와 roll/pitch/yaw torque를 만듭니다.

<p align="center">
  <img src="./assets/demos/motor-fault-demo.gif" width="900" alt="Motor-fault injection demonstration">
</p>
<div align="center">

  #### 모터 고장 주입 데모 (왼쪽: 평가용 Simulink scope)

</div>

### 바람 외란 주입 (Wind Disturbance Injection)

<p align="center">
  <img src="./assets/images/thesis-wind-injection.png" width="100%" alt="Wind injection path">
</p>

Wind injector가 mean wind, variance, maximum speed를 ROS로 수정된 Gazebo wind
plugin에 보내면, plugin이 시뮬레이션 world에 바람을 적용하고 motor model을 통해
각 rotor에도 바람이 적용됩니다.

- **Steady wind**: 일정한 mean wind *w̄ = [w̄<sub>x</sub>, w̄<sub>y</sub>, w̄<sub>z</sub>]*.
- **Turbulent wind**: 매 step마다 각 축을 *N(w̄<sub>i</sub>, σ<sub>w</sub><sup>2</sup>)* 에서
  샘플링하고 ±*w<sub>max,i</sub>* 로 제한합니다.

<p align="center">
  <img src="./assets/demos/wind-disturbance-demo.gif" width="900" alt="Wind-disturbance demonstration">
</p>
<div align="center">

  #### 바람 외란 주입 데모

</div>

<details>
<summary>바람 방향과 rotor aerodynamic model</summary>

<p align="center">
  <img src="./assets/images/thesis-wind-aerodynamic-model.png" width="100%" alt="Wind model, wind directions, and rotor aerodynamic model">
</p>
<div align="center">

  #### (a) Steady / turbulent wind, (b) mean wind 방향, (c) 단일 rotor에 작용하는 힘과 모멘트

</div>

각 rotor에서의 상대 공기 속도를 rotor 축에 평행한 성분과 수직인 성분으로
나눕니다. 평행 성분은 thrust를 줄이고, 수직 성분은 drag (H-) force와 rolling
moment를 만듭니다. Gazebo rotor model에 대한 자세한 내용은
https://github.com/PX4/PX4-SITL_gazebo-classic/issues/110 을 참고하세요.

</details>

## 평가 지표와 Safety Performance Envelope

각 시나리오는 Simulink에서 100 Hz, 0.5 s moving-average window로 계산한 두 지표로
평가합니다.

- **Tracking error *e<sub>max</sub>***: 바람 주입 이후 moving-average position error의 최댓값 (성능).
- **FCM<sub>min</sub>**: moving-average **Feasibly Controllable Metric** 의 최솟값
  (van Beers et al., ICRA 2024). 회전 동역학이 controllable하고, model mismatch를
  보정하는 데 필요한 입력 변화가 남은 motor-speed margin 안에 있으면 1, 아니면 0입니다 (안전성).
- **Loss of control (LOC)**: position error가 한 번이라도 10 m를 넘으면 LOC로
  기록합니다 (FCM<sub>min</sub> = 0, *e<sub>max</sub>* = 10 m).

<p align="center">
  <img src="./assets/images/thesis-spe-concept.png" width="100%" alt="SPE construction and analysis">
</p>

**SPE** 는 운용 조건(operating condition) grid 위에서 만듭니다. 여기서는 mean wind
(*w̄<sub>x</sub>*, *w̄<sub>y</sub>*) ∈ [−20, 20] m/s, 1 m/s 간격(41 × 41 = 1,681
시나리오)입니다. **높이는 FCM<sub>min</sub>**, **색은 *e<sub>max</sub>*** 입니다.
SPE를 FCM<sub>min</sub> threshold로 자르면(slice) 운용 가능 영역(operable region)과
그 안의 tracking error 분포를 얻습니다. SPE는 hardware, controller, FTC, failure의
조합 하나마다 하나씩 만듭니다.

### 자동 테스트 절차 (Automated Test Procedure)

시나리오마다 자동화 스크립트가 다음을 수행합니다.

1. PX4, Gazebo, ROS, Simulink model을 실행하고 목표 hover 위치(20 m)로 비행합니다.
2. 모터 고장을 주입한 뒤 바람을 주입합니다.
3. 바람 주입 시점부터 정해진 시간 동안 데이터를 수집합니다.
4. *e<sub>max</sub>* 와 FCM<sub>min</sub> 을 계산하고 저장합니다.
5. 모든 프로그램을 종료하고 초기화해서, 모든 시나리오가 같은 상태에서 시작하도록 합니다.

시나리오 하나에 약 2분이 걸리므로, 1,681개 시나리오 전체(exhaustive) SPE는 약 56시간이 걸립니다.

## SPE 결과 (SPE Results)

모든 케이스는 Octo-H가 20 m에서 hover하는 상태에서 turbulent wind
(σ<sub>w</sub><sup>2</sup> = 5 m²/s², *w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s)를 적용했습니다.
각 그림에서 (a)는 PID, (b)는 MPC입니다.

### Nominal (고장 없음)

<p align="center">
  <img src="./assets/images/thesis-spe-nominal.png" width="100%" alt="SPE, nominal">
</p>

### Outer motor 1 & 5 고장 (without FTC)

<p align="center">
  <img src="./assets/images/thesis-spe-motor15-noftc.png" width="100%" alt="SPE, motors 1 and 5 failed without FTC">
</p>

### Outer motor 1 & 5 고장, PID with FTC

<p align="center">
  <img src="./assets/images/thesis-spe-motor15-ftc-pid.png" width="55%" alt="SPE, motors 1 and 5 failed, PID with FTC">
</p>

### Inner motor 7 & 8 고장

<p align="center">
  <img src="./assets/images/thesis-spe-motor78.png" width="100%" alt="SPE, motors 7 and 8 failed">
</p>

<details>
<summary>SPE slice와 tracking error 분포</summary>

#### Nominal
<img src="./assets/images/thesis-slice-nominal.png" width="100%" alt="SPE slices, nominal">

#### Motor 1 & 5 고장 (without FTC)
<img src="./assets/images/thesis-slice-motor15-noftc.png" width="100%" alt="SPE slices, motors 1 and 5 failed without FTC">

#### Motor 1 & 5 고장, PID with FTC
<img src="./assets/images/thesis-slice-motor15-ftc-pid.png" width="100%" alt="SPE slices, motors 1 and 5 failed, PID with FTC">

#### Motor 7 & 8 고장
<img src="./assets/images/thesis-slice-motor78.png" width="100%" alt="SPE slices, motors 7 and 8 failed">

</details>

| Case | Controller | LOC 시나리오 (1,681개 중) | FCM<sub>min</sub> ≥ 0.5 / 0.9 / 1.0 영역 | 영역 내 평균 *e<sub>max</sub>*, FCM<sub>min</sub> ≥ 0.5 → 1.0 |
| --- | --- | --- | --- | --- |
| Nominal | PID | 41 (2.4%) | 97.4% / 90.3% / 64.5% | 1.93 → 1.48 m |
| Nominal | MPC | 40 (2.4%) | 98.0% / 95.1% / 72.8% | 3.47 → 2.98 m |
| Motor 1 & 5, without FTC | PID | 1,515 (90.1%) | 9.8% / 4.0% / 0.6% | 4.88 → 2.80 m |
| Motor 1 & 5, without FTC | MPC | 1,008 (60.0%) | 39.5% / 28.4% / 9.4% | 3.93 → 2.81 m |
| Motor 1 & 5, with FTC | PID | 1,293 (76.9%) | 21.0% / 10.4% / 1.7% | 2.90 → 1.01 m |
| Motor 7 & 8 | PID | 56 (3.3%) | 97.3% / 94.3% / 75.4% | 1.66 → 1.34 m |
| Motor 7 & 8 | MPC | 60 (3.6%) | 97.1% / 94.6% / 84.8% | 3.51 → 3.18 m |

주요 결과:

- **Nominal**: LOC는 두 바람 성분이 모두 16 m/s 이상인 네 모서리에서만 발생합니다.
  MPC는 controllable 영역이 더 넓고, PID는 tracking error가 더 작습니다. 기체가 길어
  roll 방향 제어력이 pitch보다 작기 때문에 crosswind(*w̄<sub>y</sub>*, roll 축)에서
  margin이 먼저 줄어듭니다.
- **Outer motor 1 & 5**: 운용 가능 영역이 크게 줄고 *w̄<sub>x</sub>* 방향으로 비대칭이
  됩니다. MPC가 PID보다 훨씬 넓은 범위에서 비행을 유지합니다.
- **FTC** (PID): LOC 시나리오가 222개 줄고, 운용 가능 영역이 주로 crosswind 쪽으로
  넓어지며, 영역 내 tracking error도 줄어듭니다.
- **Inner motor 7 & 8**: SPE가 nominal과 거의 비슷합니다. 고장 모터의 개수보다
  위치가 더 중요합니다.

## GPR Surrogate와 Adaptive Sampling을 이용한 효율적 테스트

<p align="center">
  <img src="./assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">
</p>

SPE의 모든 시나리오를 실행하는 데는 비용이 크기 때문에, surrogate model로
**다음에 실행할 SILS 시나리오** 를 고릅니다.

1. **Initial sampling**: Latin hypercube sampling (LHS)으로 41개 시나리오 선택.
2. 선택한 시나리오를 **SILS simulation** 으로 실행해 (FCM<sub>min</sub>, *e<sub>max</sub>*) 를 얻습니다.
3. 지표마다 하나씩, **두 개의 독립 GPR** 을 학습합니다. Kernel은 **Matérn 3/2 ARD**,
   mean은 constant입니다. 데이터가 추가될 때마다 이전 hyperparameter에서 시작해
   다시 추정합니다 (**warm start**).
4. **UCB adaptive sampling** (*a = μ + κσ*): iteration마다 GPR별로 하나씩, 새 시나리오
   두 개를 고릅니다. 홀수 *t* 에는 **risk** 방향(낮은 FCM, 큰 error), 짝수 *t* 에는
   **safe** 방향(높은 FCM, 작은 error)으로 번갈아 선택합니다.
5. *T* = 100 iteration 후 (41 + 2·100 = **241회 시뮬레이션**), 1,681개 시나리오 전체에
   대한 GPR 예측으로 SPE를 만듭니다.

Exhaustive grid는 surrogate 검증에만 쓰고, 샘플 선택이나 종료 판단에는 쓰지 않습니다.
공개된 스크립트는 선택된 시나리오의 결과를 41 × 41 exhaustive SILS campaign
데이터에서 읽어 오므로, surrogate를 전체 ground truth와 바로 비교할 수 있습니다.
자세한 내용은 [`PX4_testbed/gp_surrogate/`](./PX4_testbed/gp_surrogate/) 를 참고하세요.

### 결과 (Results)

<p align="center">
  <img src="./assets/images/thesis-gpr-gt-comparison.png" width="85%" alt="Ground truth vs GPR SPE">
</p>
<div align="center">

  #### Exhaustive ground truth SPE vs GPR SPE, t = 0 (41회) 및 t = 100 (241회)

</div>

<p align="center">
  <img src="./assets/images/thesis-gpr-rmse-mae.png" width="85%" alt="GPR RMSE and MAE over iterations">
</p>
<div align="center">

  #### Iteration에 따른 FCM<sub>min</sub>, *e<sub>max</sub>* 의 RMSE / MAE

</div>

<p align="center">
  <img src="./assets/images/thesis-gpr-sampling-evolution.png" width="100%" alt="GPR predictive mean, uncertainty, and selected scenarios over iterations">
</p>
<div align="center">

  #### Predictive mean, uncertainty, 선택된 시나리오의 변화 (MPC, motor 1 & 5)

</div>

| Case | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 |
| --- | --- | --- |
| PID, nominal | 0.95 → 0.35 m | 0.17 → 0.09 |
| MPC, nominal | 0.59 → 0.22 m | 0.14 → 0.06 |
| PID, motor 1 & 5 | 1.06 → 0.94 m | 0.21 → 0.16 |
| MPC, motor 1 & 5 | 1.48 → 1.14 m | 0.23 → 0.19 |

| Method | 시뮬레이션 횟수 | 테스트 시간 |
| --- | --- | --- |
| Exhaustive SILS | 1,681 | 3,362 min (56.0 h) |
| GPR + UCB adaptive sampling | 241 (14.3%) | 482 min (8.0 h), **−85.7%** |

## Attainable Control Set (ACS)

<p align="center">
  <img src="./assets/images/attainable-control-set.png" width="100%" alt="Comparison of ACS in fault and normal state">
</p>
<div align="center">

  #### 고장 / 정상 상태의 ACS 비교

</div>

정상 상태와 고장 상태에서 사용할 수 있는 roll, pitch, yaw moment와 thrust 영역을
비교합니다. 고장이 attainable control set (ACS)을 어떻게 바꾸는지 형상으로 바로
확인할 수 있습니다. 스크립트는 `PX4_testbed/octocopter_matlab/octocopter_ACS/` 에 있습니다.

## HIL 및 실내 비행 실험 (HIL & Indoor Flight Experiments)

<p align="center">
  <img src="./assets/images/hil-indoor-testbed.png" width="100%" alt="HIL and indoor flight testbed">
</p>

Octo-H와 모터 배치가 같은 축소 기체로 시뮬레이션 경향을 검증했습니다.

- 같은 수정 PX4를 올린 Holybro Pixhawk 4 + NVIDIA Jetson Xavier NX
- Arduino Mega 2560과 solid-state relay로 PWM을 끊어 모터 고장 주입
- OptiTrack motion capture로 position과 attitude 측정
- SILS와 같은 ROS / MAVLink / MATLAB-Simulink / QGroundControl 지상 환경
- 산업용 선풍기로 바람 생성, 추진계 thrust 측정 장치

| Failure | FCM<sub>min</sub> | *e<sub>max</sub>* |
| --- | --- | --- |
| Outer motor 1 & 5 | 0.24 | 1.16 m |
| Inner motor 7 & 8 | 0.87 | 0.23 m |

<table>
  <tr>
    <td align="center">
      <img src="./assets/demos/indoor-flight-demo_1_8_fault.gif"
           width="240"
           alt="Indoor flight with motors 1 and 8 fault">
    </td>
    <td align="center">
      <img src="./assets/demos/indoor-flight-demo_3_8fault.gif"
           width="240"
           alt="Indoor flight with motors 3 and 8 fault">
    </td>
    <td align="center">
      <img src="./assets/demos/hil-setup-demo.gif"
           width="240"
           alt="HIL test setup">
    </td>
  </tr>
  <tr>
    <td align="center"><b>Motor 1 & 8 고장</b></td>
    <td align="center"><b>Motor 3 & 8 고장</b></td>
    <td align="center"><b>HIL 테스트 환경</b></td>
  </tr>
</table>

## 저장소 구성 (Repository Guide)

| 경로 | 내용 |
| --- | --- |
| [`PX4_testbed/`](./PX4_testbed/) | PX4/Gazebo 수정 코드, Octo-H model, 자동화 스크립트, MATLAB 도구 |
| [`PX4_testbed/gp_surrogate/`](./PX4_testbed/gp_surrogate/) | GPR surrogate + UCB adaptive sampling 스크립트, SPE dataset, GPR 결과 |
| [`catkin_workspace`](https://github.com/Gipyo-Park/catkin_workspace) (submodule) | ROS package: MAVROS 고장 명령 plugin, MPC controller, PX4 bridge, wind node |
| [`docs/`](./docs/) | 상세 문서 |
| [`assets/`](./assets/) | 문서에 쓰인 그림과 데모 GIF |

> 이 저장소의 코드는 테스트베드의 snapshot입니다. 논문 실험에는 이후 버전의
> 자동화 스크립트를 사용했습니다. 위의 방법 설명은 논문을 따르고, 폴더별 가이드는
> 이 저장소에 있는 코드를 기준으로 설명합니다.

## 문서 (Documentation)

- [SILS와 시나리오 주입](./docs/sils.md)
- [SPE와 GPR 기반 효율적 테스트](./docs/performance-evaluation.md)
- [HIL 및 실내 비행 실험](./docs/hil-indoor-flight.md)
- [PX4 testbed 폴더 가이드](./PX4_testbed/README.md)
- [GPR surrogate 가이드](./PX4_testbed/gp_surrogate/README.md)
- [ROS workspace package 가이드](https://github.com/Gipyo-Park/catkin_workspace)

## Submodule 포함 Clone

```bash
git clone --recurse-submodules \
  https://github.com/Gipyo-Park/px4-ros-simulation-testbed.git
```

이미 clone한 경우:

```bash
git submodule update --init --recursive
```

## 사용 기술 (Core Technologies)

`PX4` `Pixhawk` `ROS` `Gazebo Classic` `MAVLink` `MAVROS` `acados`  
`MATLAB` `Simulink` `Gaussian Process Regression` `C++` `Python` `QGroundControl` `Ubuntu`

## Acknowledgements

이 저장소는 [PX4 Autopilot](https://github.com/PX4/PX4-Autopilot),
[MAVROS](https://github.com/mavlink/mavros),
[MAVLink](https://github.com/mavlink/mavlink),
[Gazebo ROS packages](https://github.com/ros-simulation/gazebo_ros_pkgs),
[AIRo Control Interface](https://github.com/HKPolyU-UAV/airo_control_interface)
의 구성 요소를 통합하고 수정해서 사용합니다. 원본 라이선스와 문서는 각 upstream
프로젝트를 참고하세요. FCM은 van Beers et al., ICRA 2024를 따릅니다.
