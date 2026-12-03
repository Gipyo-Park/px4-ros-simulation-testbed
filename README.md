# PX4–ROS Simulation Testbed

> A software-in-the-loop (SILS) testbed for comprehensive and efficient flight
> safety assessment of multirotors under motor failures and wind, using the
> **Safety Performance Envelope (SPE)** and a **Gaussian-process (GPR) surrogate
> with UCB adaptive sampling**.

This repository contains the PX4/Gazebo/ROS/MATLAB testbed developed for the
master's thesis *"Comprehensive and Efficient Flight Safety Assessment for
Multirotors via Safety Performance Envelope"* (G. Park, UNIST). The testbed
injects motor failures and wind into a PX4-controlled octocopter (Octo-H)
during flight, runs test scenarios automatically, and evaluates each scenario
with two complementary metrics: **tracking error** (performance) and the
**Feasibly Controllable Metric, FCM** (controllability/safety).

## What This Testbed Demonstrates

- PX4 v1.14.0-based SILS that injects **motor failures** and **wind** in flight
- **Fault-tolerant control (FTC)** on/off through failure-aware control reallocation
- Two position controllers on the same vehicle: **PX4 PID** and **MPC** (ROS)
- Automated execution of 1,681 wind scenarios per configuration with data collection
- **Safety Performance Envelope**: a 3D map of FCM (height) and tracking error (color)
- **GPR surrogate + UCB adaptive sampling**: the SPE from 241 instead of 1,681 simulations (−85.7% test time)
- HIL and indoor flight experiments with the same software stack

## SILS System Architecture

<p align="center">
  <img src="./assets/images/thesis-sils-architecture.png" width="100%" alt="SILS architecture">
</p>

The SILS environment has four parts:

| Part | Implementation | Role |
| --- | --- | --- |
| Flight-control software | PX4 v1.14.0 (modified) + ROS controller | State estimation, control, control allocation, FTC |
| Physics simulation | Gazebo Classic (PX4 SITL plugins, modified) | Octo-H motion, motors, sensors, wind |
| Communication middleware | MAVLink + ROS (MAVROS) | Failure/wind commands, setpoints, states |
| Test management and evaluation | MATLAB/Simulink (+ QGroundControl for monitoring) | Scenario execution, tracking error and FCM calculation |

PX4 sends motor commands to Gazebo and receives simulated IMU/GPS data. The
estimated states are sent to the ROS controller and to MATLAB/Simulink, and
Simulink computes the tracking error and the FCM from the vehicle states and
the motor speeds reported by Gazebo. Because the PX4 firmware itself runs in
the loop, estimation, control, and allocation behave as on the real vehicle.

<p align="center">
  <img src="./assets/images/integrated-sils-environment.png" width="100%" alt="Integrated SILS runtime environment">
</p>
<div align="center">

  #### Integrated SILS runtime environment

</div>

<p align="center">
  <img src="./assets/demos/sils-automation-demo_1_3_5_fault.gif" width="900" alt="Automated SILS execution">
</p>

### Vehicle and Flight-Control Software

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

The Octo-H has eight motors in two longitudinal columns. Motors **1, 2, 4, 5**
are the **outer** motors (1.08 m from the CG along x) and motors **3, 6, 7, 8**
are the **inner** motors (0.36 m).

- **Position controller** (high level), one of:
  - **PID**: the default cascaded PX4 position controller (`ctrl_px4_internal` in the result folders).
  - **MPC**: the ROS `airo_control_interface` position MPC (acados), which sends
    collective thrust and roll/pitch commands to PX4 through MAVROS
    (`controller_type: mpc`, `use_attitude_controller: false`; `ctrl_airo_mpc`).
- **Attitude controller**: the default PX4 attitude controller in every configuration.
- **Control allocator** (low level): pseudo-inverse allocation in PX4, with FTC on or off.

## SILS Scenario Injection

### Motor Fault Injection

<p align="center">
  <img src="./assets/images/thesis-motor-fault-injection.png" width="100%" alt="Motor fault injection path">
</p>

A failure is a complete loss of selected motors (α<sub>i</sub> ∈ {0, 1}). The
failure injector on the ROS side sends the failed motor number(s) over MAVLink
(a custom MAVROS plugin); PX4 publishes them on uORB, and the **control
allocator** cuts the failed motors' outputs. Stock PX4 v1.14.0 cannot specify
both the failed motor and FTC use from outside during flight, so the MAVLink
handling and the allocator were modified.

- **Without FTC** (failure-unaware): the nominal allocation matrix *B* is kept;
  only the failed motors' outputs are cut.
- **With FTC** (failure-aware): the failed motors' columns are removed,
  *B<sub>f</sub> = B·diag(α)*, and the commands are reallocated with the
  pseudo-inverse *B<sub>f</sub><sup>†</sup>* so the healthy motors still produce
  thrust and roll/pitch/yaw torques.

<p align="center">
  <img src="./assets/demos/motor-fault-demo.gif" width="900" alt="Motor-fault injection demonstration">
</p>
<div align="center">

  #### Motor-fault injection demonstration (Left: Simulink scope for evaluation)

</div>

### Wind Disturbance Injection

<p align="center">
  <img src="./assets/images/thesis-wind-injection.png" width="100%" alt="Wind injection path">
</p>

The wind injector sends the mean wind, variance, and maximum speed through ROS
to a modified Gazebo wind plugin, which applies the wind to the simulated world
and, through the motor model, to each rotor.

- **Steady wind**: a constant mean wind *w̄ = [w̄<sub>x</sub>, w̄<sub>y</sub>, w̄<sub>z</sub>]*.
- **Turbulent wind**: at every step each axis is sampled from
  *N(w̄<sub>i</sub>, σ<sub>w</sub><sup>2</sup>)* and clipped to ±*w<sub>max,i</sub>*.

<p align="center">
  <img src="./assets/demos/wind-disturbance-demo.gif" width="900" alt="Wind-disturbance demonstration">
</p>
<div align="center">

  #### Wind-disturbance demonstration

</div>

<details>
<summary>Wind directions and rotor aerodynamic model</summary>

<p align="center">
  <img src="./assets/images/thesis-wind-aerodynamic-model.png" width="100%" alt="Wind model, wind directions, and rotor aerodynamic model">
</p>
<div align="center">

  #### (a) Steady and turbulent wind, (b) mean-wind directions, (c) forces and moments on a single rotor

</div>

The relative air velocity at each rotor is split into components parallel and
perpendicular to the rotor axis. The parallel component reduces thrust, and the
perpendicular component produces a drag (H-) force and a rolling moment.
For more details on the Gazebo rotor model, please refer to
https://github.com/PX4/PX4-SITL_gazebo-classic/issues/110.

</details>

## Evaluation Metrics & Safety Performance Envelope

Each scenario is evaluated with two metrics, computed in Simulink at 100 Hz
with a 0.5 s moving-average window:

- **Tracking error *e<sub>max</sub>***: the maximum moving-average position error after wind injection (performance).
- **FCM<sub>min</sub>**: the minimum moving-average **Feasibly Controllable Metric**
  (van Beers et al., ICRA 2024).
  FCM is 1 when the rotational dynamics remain controllable and the input change
  needed to correct the model mismatch is within the remaining motor-speed margin, and 0 otherwise (safety).
- **Loss of control (LOC)**: if the position error exceeds 10 m at any time, the
  scenario is recorded as LOC (FCM<sub>min</sub> = 0, *e<sub>max</sub>* = 10 m).

<p align="center">
  <img src="./assets/images/thesis-spe-concept.png" width="100%" alt="SPE construction and analysis">
</p>

The **SPE** is built on a grid of operating conditions, here the mean wind
(*w̄<sub>x</sub>*, *w̄<sub>y</sub>*) ∈ [−20, 20] m/s in 1 m/s steps (41 × 41 = 1,681
scenarios). The **height is FCM<sub>min</sub>** and the **color is *e<sub>max</sub>***.
Slicing the SPE at an FCM<sub>min</sub> threshold gives the operable region and
the tracking-error distribution inside it. One SPE is built for each fixed
combination of hardware, controller, FTC, and failure.

### Automated Test Procedure

For every scenario, the automation:

1. Starts PX4, Gazebo, ROS, and the Simulink model, and flies to the target hover position (20 m).
2. Injects the motor failure, then the wind.
3. Collects data for a fixed duration from the wind-injection step.
4. Computes and saves *e<sub>max</sub>* and FCM<sub>min</sub>.
5. Terminates and resets all programs so every scenario starts from the same state.

One scenario takes about 2 minutes, so an exhaustive 1,681-scenario SPE takes about 56 hours.

## SPE Results

All cases use the Octo-H hovering at 20 m under turbulent wind
(σ<sub>w</sub><sup>2</sup> = 5 m²/s², *w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s).
In each figure, (a) is PID and (b) is MPC.

### Nominal

<p align="center">
  <img src="./assets/images/thesis-spe-nominal.png" width="100%" alt="SPE, nominal">
</p>

### Outer Motors 1 & 5 Failed (without FTC)

<p align="center">
  <img src="./assets/images/thesis-spe-motor15-noftc.png" width="100%" alt="SPE, motors 1 and 5 failed without FTC">
</p>

### Outer Motors 1 & 5 Failed, PID with FTC

<p align="center">
  <img src="./assets/images/thesis-spe-motor15-ftc-pid.png" width="55%" alt="SPE, motors 1 and 5 failed, PID with FTC">
</p>

### Inner Motors 7 & 8 Failed

<p align="center">
  <img src="./assets/images/thesis-spe-motor78.png" width="100%" alt="SPE, motors 7 and 8 failed">
</p>

<details>
<summary>SPE slices and tracking-error distributions</summary>

#### Nominal
<img src="./assets/images/thesis-slice-nominal.png" width="100%" alt="SPE slices, nominal">

#### Motors 1 & 5 failed (without FTC)
<img src="./assets/images/thesis-slice-motor15-noftc.png" width="100%" alt="SPE slices, motors 1 and 5 failed without FTC">

#### Motors 1 & 5 failed, PID with FTC
<img src="./assets/images/thesis-slice-motor15-ftc-pid.png" width="100%" alt="SPE slices, motors 1 and 5 failed, PID with FTC">

#### Motors 7 & 8 failed
<img src="./assets/images/thesis-slice-motor78.png" width="100%" alt="SPE slices, motors 7 and 8 failed">

</details>

| Case | Controller | LOC scenarios (of 1,681) | Area with FCM<sub>min</sub> ≥ 0.5 / 0.9 / 1.0 | Mean *e<sub>max</sub>* in region, FCM<sub>min</sub> ≥ 0.5 → 1.0 |
| --- | --- | --- | --- | --- |
| Nominal | PID | 41 (2.4%) | 97.4% / 90.3% / 64.5% | 1.93 → 1.48 m |
| Nominal | MPC | 40 (2.4%) | 98.0% / 95.1% / 72.8% | 3.47 → 2.98 m |
| Motors 1 & 5, without FTC | PID | 1,515 (90.1%) | 9.8% / 4.0% / 0.6% | 4.88 → 2.80 m |
| Motors 1 & 5, without FTC | MPC | 1,008 (60.0%) | 39.5% / 28.4% / 9.4% | 3.93 → 2.81 m |
| Motors 1 & 5, with FTC | PID | 1,293 (76.9%) | 21.0% / 10.4% / 1.7% | 2.90 → 1.01 m |
| Motors 7 & 8 | PID | 56 (3.3%) | 97.3% / 94.3% / 75.4% | 1.66 → 1.34 m |
| Motors 7 & 8 | MPC | 60 (3.6%) | 97.1% / 94.6% / 84.8% | 3.51 → 3.18 m |

Key observations:

- **Nominal**: LOC occurs only at the four corners where both wind components
  are ≥ 16 m/s. MPC keeps a larger controllable region, while PID keeps a smaller
  tracking error. Crosswind (*w̄<sub>y</sub>*, roll axis) erodes the margin first
  because the long frame has less roll authority than pitch authority.
- **Outer motors 1 & 5**: the operable region shrinks drastically and becomes
  asymmetric in *w̄<sub>x</sub>*. MPC keeps flying over a much wider range than PID.
- **FTC** (PID): 222 fewer LOC scenarios, the operable region expands mainly toward
  the crosswind side, and the tracking error inside it drops.
- **Inner motors 7 & 8**: the SPE stays close to nominal. Failure location
  matters more than the number of failed motors.

## Efficient Testing with GPR Surrogate & Adaptive Sampling

<p align="center">
  <img src="./assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">
</p>

Running every scenario of an SPE is expensive, so the testbed uses a surrogate
model to decide **which SILS scenarios to run next**:

1. **Initial sampling**: 41 scenarios by Latin hypercube sampling.
2. **SILS simulation** of the selected scenarios gives (FCM<sub>min</sub>, *e<sub>max</sub>*).
3. **Two independent GPRs** (one per metric) with a **Matérn 3/2 ARD kernel** and a constant mean.
   The hyperparameters are re-estimated whenever data are added, starting from the
   previous estimates (**warm start**).
4. **UCB adaptive sampling** (*a = μ + κσ*): each iteration selects two new scenarios,
   one from each GPR, alternating between the **risk** direction (low FCM, high error; odd *t*)
   and the **safe** direction (high FCM, low error; even *t*).
5. After *T* = 100 iterations (41 + 2·100 = **241 simulations**), the SPE is built from the
   GPR predictions over all 1,681 scenarios.

The exhaustive grid is used only to validate the surrogate, never to choose
samples or to stop. In the released script the outcomes of the selected
scenarios are taken from the exhaustive 41 × 41 SILS campaign, which makes the
surrogate directly comparable with the full ground truth. See
[`PX4_testbed/gp_surrogate/`](./PX4_testbed/gp_surrogate/).

### Results

<p align="center">
  <img src="./assets/images/thesis-gpr-gt-comparison.png" width="85%" alt="Ground truth vs GPR SPE">
</p>
<div align="center">

  #### SPE from exhaustive ground truth vs GPR at t = 0 (41 runs) and t = 100 (241 runs)

</div>

<p align="center">
  <img src="./assets/images/thesis-gpr-rmse-mae.png" width="85%" alt="GPR RMSE and MAE over iterations">
</p>
<div align="center">

  #### RMSE and MAE of FCM<sub>min</sub> and *e<sub>max</sub>* over iterations

</div>

<p align="center">
  <img src="./assets/images/thesis-gpr-sampling-evolution.png" width="100%" alt="GPR predictive mean, uncertainty, and selected scenarios over iterations">
</p>
<div align="center">

  #### Evolution of the predictive mean, uncertainty, and selected scenarios (MPC, motors 1 & 5)

</div>

| Case | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 |
| --- | --- | --- |
| PID, nominal | 0.95 → 0.35 m | 0.17 → 0.09 |
| MPC, nominal | 0.59 → 0.22 m | 0.14 → 0.06 |
| PID, motors 1 & 5 | 1.06 → 0.94 m | 0.21 → 0.16 |
| MPC, motors 1 & 5 | 1.48 → 1.14 m | 0.23 → 0.19 |

| Method | Simulations | Test time |
| --- | --- | --- |
| Exhaustive SILS | 1,681 | 3,362 min (56.0 h) |
| GPR + UCB adaptive sampling | 241 (14.3%) | 482 min (8.0 h), **−85.7%** |

## Attainable Control Set

<p align="center">
  <img src="./assets/images/attainable-control-set.png" width="100%" alt="Comparison of ACS in fault and normal state">
</p>
<div align="center">

  #### Comparison of ACS in fault and normal state

</div>

The available roll, pitch, yaw moment, and thrust domains are compared under
normal and failure conditions. The resulting geometry provides a direct view
of how a fault changes the attainable control set (ACS). The scripts are in
`PX4_testbed/octocopter_matlab/octocopter_ACS/`.

## HIL & Indoor Flight Experiments

<p align="center">
  <img src="./assets/images/thesis-indoor-flight-test.png" width="100%" alt="Indoor flight test and environment">
</p>

The simulation trend was validated with a scaled-down vehicle that has the same
motor arrangement as the Octo-H:

- Holybro Pixhawk 4 running the same modified PX4, with an NVIDIA Jetson Xavier NX
- Motor failures injected by cutting PWM with an Arduino Mega 2560 and a solid-state relay
- OptiTrack motion capture for position and attitude
- The same ROS / MAVLink / MATLAB-Simulink / QGroundControl ground setup as the SILS
- Wind from an industrial fan; thrust-measurement setup for the propulsion system

| Failure | FCM<sub>min</sub> | *e<sub>max</sub>* |
| --- | --- | --- |
| Outer motors 1 & 5 | 0.24 | 1.16 m |
| Inner motors 7 & 8 | 0.87 | 0.23 m |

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
    <td align="center"><b>Motors 1 & 8 Fault</b></td>
    <td align="center"><b>Motors 3 & 8 Fault</b></td>
    <td align="center"><b>HIL Test Setup</b></td>
  </tr>
</table>

## Repository Guide

| Path | Purpose |
| --- | --- |
| [`PX4_testbed/`](./PX4_testbed/) | PX4/Gazebo modifications, Octo-H models, automation scripts, and MATLAB tools |
| [`PX4_testbed/gp_surrogate/`](./PX4_testbed/gp_surrogate/) | GPR surrogate + UCB adaptive sampling script, SPE datasets, and GPR results |
| [`catkin_workspace`](https://github.com/Gipyo-Park/catkin_workspace) (submodule) | ROS packages: MAVROS fault-command plugin, MPC controller, PX4 bridge, wind nodes |
| [`docs/`](./docs/) | Detailed documentation |
| [`assets/`](./assets/) | Figures and demo GIFs used in the documentation |

> The code in this repository is a snapshot of the testbed. The thesis
> campaign used a later revision of the automation scripts; the method
> descriptions above follow the thesis, and the folder guides describe the code
> as it is in this repository.

## Documentation

- [SILS and scenario injection](./docs/sils.md)
- [SPE and GPR-based efficient testing](./docs/performance-evaluation.md)
- [HIL and indoor flight experiments](./docs/hil-indoor-flight.md)
- [PX4 testbed directory guide](./PX4_testbed/README.md)
- [GPR surrogate guide](./PX4_testbed/gp_surrogate/README.md)
- [ROS workspace package guide](https://github.com/Gipyo-Park/catkin_workspace)

## Clone with Submodules

```bash
git clone --recurse-submodules \
  https://github.com/Gipyo-Park/px4-ros-simulation-testbed.git
```

If the repository has already been cloned:

```bash
git submodule update --init --recursive
```

## Core Technologies

`PX4` `Pixhawk` `ROS` `Gazebo Classic` `MAVLink` `MAVROS` `acados`  
`MATLAB` `Simulink` `Gaussian Process Regression` `C++` `Python` `QGroundControl` `Ubuntu`

## Acknowledgements

This repository integrates and modifies components from the
[PX4 Autopilot](https://github.com/PX4/PX4-Autopilot),
[MAVROS](https://github.com/mavlink/mavros),
[MAVLink](https://github.com/mavlink/mavlink),
[Gazebo ROS packages](https://github.com/ros-simulation/gazebo_ros_pkgs), and
[AIRo Control Interface](https://github.com/HKPolyU-UAV/airo_control_interface)
ecosystems. Refer to each upstream project for its original license and
documentation. The FCM follows van Beers et al., ICRA 2024.
