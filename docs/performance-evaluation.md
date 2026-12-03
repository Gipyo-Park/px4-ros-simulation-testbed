# Safety Performance Envelope and GPR-Based Efficient Testing

## Evaluation Metrics

Both metrics are computed in Simulink (`gp_matlab/data_collection.slx`) at
Δt = 0.01 s with a moving-average window of N<sub>w</sub> = 50 samples (0.5 s),
from the wind-injection step to the end of the scenario.

### Tracking error

*e(k) = ‖p<sub>r</sub>(k) − p(k)‖*, and *e<sub>max</sub>* is the maximum of its
moving average. It measures **performance**.

### Feasibly Controllable Metric (FCM)

FCM follows van Beers et al. (ICRA 2024) and measures **controllability**:

1. The rotational dynamics are written in incremental form with the measured
   motor speeds as inputs, and a correction factor *M<sub>k</sub>* from the
   correlation between measured and predicted responses.
2. The model mismatch *e<sub>m</sub>* gives the input change needed to correct it,
   *Δu<sub>c</sub> = (B<sub>Ω</sub>M<sub>k</sub>)<sup>−1</sup> e<sub>m</sub>*.
3. The available margin *Δu<sub>max</sub>* is how far the motors can still speed
   up or slow down within one motor time constant.
4. **FCM(k) = 1** if the controllability matrix has full rank and
   |*Δu<sub>c</sub>*| ≤ *Δu<sub>max</sub>*; otherwise 0.

FCM<sub>min</sub> is the minimum of the moving average of FCM.

### Loss of control

<table>
  <tr>
    <td width="50%"><img src="../assets/images/thesis-loc-attitude-saturation.png" width="100%" alt="Vehicle pushed away by wind under attitude saturation"></td>
    <td width="50%"><img src="../assets/images/thesis-loc-position-deviation.png" width="100%" alt="Position deviation beyond the allowable range"></td>
  </tr>
</table>

A vehicle can keep a control margin and still be pushed away by the wind when
attitude or velocity limits stop it from holding position. Therefore, if the
position error exceeds δ<sub>e</sub> = 10 m at any time, the scenario is LOC and is
recorded as FCM<sub>min</sub> = 0 and *e<sub>max</sub>* = 10 m.

## Safety Performance Envelope

<img src="../assets/images/thesis-spe-concept.png" width="100%" alt="SPE construction and analysis">

1. Define a grid of operating conditions. Here the mean wind
   (*w̄<sub>x</sub>*, *w̄<sub>y</sub>*) ∈ [−20, 20] m/s, step 1 m/s → 1,681 scenarios.
2. Run every scenario and record *e<sub>max</sub>* and FCM<sub>min</sub>.
3. Interpolate both onto a finer grid and smooth them with a Gaussian filter.
4. Draw the 3D envelope: **height = FCM<sub>min</sub> (safety)**, **color = *e<sub>max</sub>* (performance)**.
5. Slice at an FCM<sub>min</sub> threshold τ to get the operable region, its area
   ratio, and the *e<sub>max</sub>* distribution inside it.

One SPE is built for each fixed combination of hardware, controller, FTC, and failure.

## SPE Results

Octo-H hovering at 20 m, turbulent wind (σ<sub>w</sub><sup>2</sup> = 5 m²/s²,
*w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s). (a) PID, (b) MPC.

### Nominal

<img src="../assets/images/thesis-spe-nominal.png" width="100%" alt="SPE, nominal">
<img src="../assets/images/thesis-slice-nominal.png" width="100%" alt="SPE slices, nominal">

### Outer motors 1 & 5 failed (without FTC)

<img src="../assets/images/thesis-spe-motor15-noftc.png" width="100%" alt="SPE, motors 1 and 5 failed without FTC">
<img src="../assets/images/thesis-slice-motor15-noftc.png" width="100%" alt="SPE slices, motors 1 and 5 failed without FTC">

### Outer motors 1 & 5 failed, PID with FTC

<img src="../assets/images/thesis-spe-motor15-ftc-pid.png" width="55%" alt="SPE, motors 1 and 5 failed, PID with FTC">
<img src="../assets/images/thesis-slice-motor15-ftc-pid.png" width="100%" alt="SPE slices, motors 1 and 5 failed, PID with FTC">

### Inner motors 7 & 8 failed

<img src="../assets/images/thesis-spe-motor78.png" width="100%" alt="SPE, motors 7 and 8 failed">
<img src="../assets/images/thesis-slice-motor78.png" width="100%" alt="SPE slices, motors 7 and 8 failed">

### Summary

| Case | Controller | LOC (of 1,681) | Area, FCM<sub>min</sub> ≥ 0.5 / 0.9 / 1.0 | Mean *e<sub>max</sub>*, FCM<sub>min</sub> ≥ 0.5 → 1.0 | Min *e<sub>max</sub>* |
| --- | --- | --- | --- | --- | --- |
| Nominal | PID | 41 (2.4%) | 97.4% / 90.3% / 64.5% | 1.93 → 1.48 m | 0.28 m |
| Nominal | MPC | 40 (2.4%) | 98.0% / 95.1% / 72.8% | 3.47 → 2.98 m | 0.61 m |
| Motors 1 & 5, without FTC | PID | 1,515 (90.1%) | 9.8% / 4.0% / 0.6% | 4.88 → 2.80 m | 2.03 m |
| Motors 1 & 5, without FTC | MPC | 1,008 (60.0%) | 39.5% / 28.4% / 9.4% | 3.93 → 2.81 m | 2.22 m |
| Motors 1 & 5, with FTC | PID | 1,293 (76.9%) | 21.0% / 10.4% / 1.7% | 2.90 → 1.01 m | 0.82 m |
| Motors 7 & 8 | PID | 56 (3.3%) | 97.3% / 94.3% / 75.4% | 1.66 → 1.34 m | 0.25 m |
| Motors 7 & 8 | MPC | 60 (3.6%) | 97.1% / 94.6% / 84.8% | 3.51 → 3.18 m | 1.30 m |

- **Nominal**: LOC only where both wind components are ≥ 16 m/s. The FCM
  degrades mainly with crosswind (*w̄<sub>y</sub>*), because the long Octo-H frame
  has less roll than pitch authority. MPC has a larger error everywhere, while
  PID's FCM drops more under strong wind.
- **Motors 1 & 5**: the safe region is roughly symmetric in *w̄<sub>y</sub>* but
  biased in *w̄<sub>x</sub>*. MPC keeps flying over a wide range with wind from
  behind; PID only in a narrow range with wind from the front.
- **FTC (PID)**: 222 fewer LOC scenarios; the region grows mainly toward the
  crosswind side, although FCM<sub>min</sub> at its edges is about 0.3.
- **Motors 7 & 8**: close to nominal; LOC only where both components are ≥ 15 m/s.
  Failures of outer motors are far more critical than failures of inner motors.

## GPR Surrogate and UCB Adaptive Sampling

<img src="../assets/images/thesis-gpr-framework-overview.png" width="100%" alt="GPR surrogate and UCB adaptive sampling framework">

### Surrogate model

- Input: *c* = [*w̄<sub>x</sub>*, *w̄<sub>y</sub>*]. Hardware, controller, FTC, and
  failure are fixed for each SPE and are not GP inputs.
- **Two independent GPRs**, one for FCM<sub>min</sub> and one for *e<sub>max</sub>*,
  *y(c) = h(c) + ε*, with *h ~ GP(m, k)* and Gaussian noise *ε* that absorbs
  the run-to-run variation from turbulence.
- **Kernel: Matérn 3/2 with ARD** (one length scale per wind component), which
  handles the abrupt changes near LOC boundaries and the vehicle's asymmetry.
  Constant mean.
- **Warm start**: the mean, signal variance, length scales, and noise are
  re-estimated by maximizing the marginal likelihood every time data are
  added, starting from the previous estimates.
- Prediction: posterior mean μ and standard deviation σ (without observation
  noise); the FCM<sub>min</sub> prediction is clipped to [0, 1].

### Adaptive sampling

UCB acquisition *a(c) = μ(c) + κσ(c)* over the scenarios not yet simulated,
with directions alternating by iteration:

| Iteration *t* | FCM<sub>min</sub> GPR (*a<sub>F</sub>*) | *e<sub>max</sub>* GPR (*a<sub>e</sub>*) |
| --- | --- | --- |
| Odd (risk) | (1 − μ<sub>F</sub>) + κσ<sub>F</sub> | μ<sub>e</sub> + κσ<sub>e</sub> |
| Even (safe) | μ<sub>F</sub> + κσ<sub>F</sub> | −μ<sub>e</sub> + κσ<sub>e</sub> |

Each iteration takes the argmax of *a<sub>F</sub>*, then the argmax of
*a<sub>e</sub>* excluding that scenario, so two new SILS runs are added per
iteration (κ = 5 in the released results).

### Procedure

1. 41 initial scenarios by Latin hypercube sampling.
2. 100 adaptive iterations → 41 + 2·100 = **241 SILS runs (14.3% of 1,681)**.
3. The final SPE is the GPR predictive mean over all 1,681 scenarios.

The exhaustive ground truth is used only for validation (RMSE and MAE over all
scenarios), never for selecting samples or stopping. In the released script the
outcome of each selected scenario is read from the exhaustive SILS campaign,
so every run of the script can be checked against the full ground truth. See
[`PX4_testbed/gp_surrogate/`](../PX4_testbed/gp_surrogate/).

### Results

<img src="../assets/images/thesis-gpr-gt-comparison.png" width="100%" alt="Ground truth vs GPR SPE">

SPE from the exhaustive ground truth (GT) and from the GPR at *t* = 0 (41 runs)
and *t* = 100 (241 runs), PID/MPC × nominal/motors 1 & 5.

<img src="../assets/images/thesis-gpr-rmse-mae.png" width="100%" alt="GPR RMSE and MAE over iterations">

<img src="../assets/images/thesis-gpr-sampling-evolution.png" width="100%" alt="GPR predictive mean, uncertainty, and selected scenarios over iterations">

Predictive mean and uncertainty over the iterations for MPC with motors 1 & 5
failed. Circles are scenarios selected by *a<sub>F</sub>* and triangles by
*a<sub>e</sub>*; risk and safe picks alternate. By *t* = 49 the prediction already
resembles the ground truth, and the maximum predictive σ drops from 2.13 m to
0.64 m for *e<sub>max</sub>* and from 0.28 to 0.11 for FCM<sub>min</sub>.

| Case | RMSE *e<sub>max</sub>*, t = 0 → 100 | RMSE FCM<sub>min</sub>, t = 0 → 100 |
| --- | --- | --- |
| PID, nominal | 0.95 → 0.35 m | 0.17 → 0.09 |
| MPC, nominal | 0.59 → 0.22 m | 0.14 → 0.06 |
| PID, motors 1 & 5 | 1.06 → 0.94 m | 0.21 → 0.16 |
| MPC, motors 1 & 5 | 1.48 → 1.14 m | 0.23 → 0.19 |

Final MAE: 0.11–0.54 m for *e<sub>max</sub>* and 0.02–0.08 for FCM<sub>min</sub>.

| Method | Simulations | Test time (≈ 2 min per scenario) |
| --- | --- | --- |
| Exhaustive SILS | 1,681 | 3,362 min (56.0 h) |
| GPR + UCB adaptive sampling | 241 | 482 min (8.0 h), **−85.7%** |

## Attainable Control Set

<img src="../assets/images/attainable-control-set.png" width="100%" alt="Comparison of ACS in fault and normal state">

The available roll, pitch, yaw-moment, and thrust combinations are compared for
nominal and faulty actuator configurations. The resulting hulls show how each
fault changes the attainable control set. Scripts:
`PX4_testbed/octocopter_matlab/octocopter_ACS/plot_ACS*.m`.
