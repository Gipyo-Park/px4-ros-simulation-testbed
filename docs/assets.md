# Asset Map

## Figures Used in the Documentation

The figures prefixed with `thesis-` are taken from the master's thesis.

| Repository path | Content | Used in |
| --- | --- | --- |
| `assets/images/thesis-sils-architecture.png` | SILS architecture (thesis Fig. 6) | README, `docs/sils.md` |
| `assets/images/integrated-sils-environment.png` | Integrated SILS runtime screenshot | README |
| `assets/images/thesis-octo-h-motor-layout.png` | Octo-H motor numbering and rotation (Fig. 2a) | README, `docs/sils.md` |
| `assets/images/thesis-octo-h-geometry.png` | Octo-H geometry *l*<sub>1</sub>, *l*<sub>2</sub>, *l*<sub>3</sub> (Fig. 2b) | — (spare) |
| `assets/images/thesis-flight-control-structure.png` | Position controller → attitude controller → allocator with FTC (Fig. 3) | README, `docs/sils.md` |
| `assets/images/thesis-motor-fault-injection.png` | Motor-failure injection path (Fig. 7a) | README, `docs/sils.md` |
| `assets/images/thesis-wind-injection.png` | Wind injection path (Fig. 7b) | README, `docs/sils.md` |
| `assets/images/thesis-wind-aerodynamic-model.png` | Wind model, wind directions, rotor forces and moments (Fig. 4) | README, `docs/sils.md` |
| `assets/images/thesis-loc-attitude-saturation.png`, `thesis-loc-position-deviation.png` | Loss-of-control criterion (Fig. 5) | `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-concept.png` | SPE construction and analysis (Fig. 8) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-nominal.png`, `thesis-slice-nominal.png` | SPE and slices, nominal (Figs. 10–11) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor15-noftc.png`, `thesis-slice-motor15-noftc.png` | Motors 1 & 5 without FTC (Figs. 12–13) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor15-ftc-pid.png`, `thesis-slice-motor15-ftc-pid.png` | Motors 1 & 5, PID with FTC (Figs. 14–15) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor78.png`, `thesis-slice-motor78.png` | Motors 7 & 8 (Figs. 16–17) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-framework-overview.png` | GPR surrogate + UCB adaptive sampling framework (Fig. 9) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-gt-comparison.png` | Ground truth vs GPR SPE (Fig. 18) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-rmse-mae.png` | RMSE/MAE over iterations (Fig. 19) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-sampling-evolution.png` | Predictive mean, σ, and selected scenarios over iterations (Fig. 20) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-indoor-flight-test.png` | Indoor flight test and environment (Fig. 21) | README, `docs/hil-indoor-flight.md` |
| `assets/images/attainable-control-set.png` | ACS in fault and normal state | README, `docs/performance-evaluation.md` |

Older figures that are no longer referenced (`sils-architecture.png`,
`motor-fault-injection.png`, `wind-disturbance-injection.png`,
`wind-aerodynamic-model.png`, `safety-envelope-*.png`,
`active-sampling-*.png`, `hil-indoor-testbed.png`) are kept in
`assets/images/` for reference.

## Demo GIFs

| Repository path | Content | Used in |
| --- | --- | --- |
| `assets/demos/sils-automation-demo_1_3_5_fault.gif` | Automated SILS execution | README |
| `assets/demos/sils-automation-demo.gif` | Earlier automated SILS recording | — |
| `assets/demos/motor-fault-demo.gif` | Motor-fault injection with the Simulink scope | README |
| `assets/demos/wind-disturbance-demo.gif` | Wind-disturbance injection | README |
| `assets/demos/indoor-flight-demo_1_8_fault.gif` | Indoor flight, motors 1 & 8 failed | README, `docs/hil-indoor-flight.md` |
| `assets/demos/indoor-flight-demo_3_8fault.gif` | Indoor flight, motors 3 & 8 failed | README, `docs/hil-indoor-flight.md` |
| `assets/demos/hil-setup-demo.gif` | HIL test setup | README, `docs/hil-indoor-flight.md` |
