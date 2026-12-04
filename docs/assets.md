# Asset 목록 (Asset Map)

## 문서에 쓰인 그림 (Figures)

이름이 `thesis-` 로 시작하는 그림은 석사 학위논문에서 가져왔습니다.

| 저장소 경로 | 내용 | 사용 위치 |
| --- | --- | --- |
| `assets/images/thesis-sils-architecture.png` | SILS 구조 (논문 Fig. 6) | README, `docs/sils.md` |
| `assets/images/integrated-sils-environment.png` | 통합 SILS 실행 화면 | README |
| `assets/images/thesis-octo-h-motor-layout.png` | Octo-H 모터 번호와 회전 방향 (Fig. 2a) | README, `docs/sils.md` |
| `assets/images/thesis-octo-h-geometry.png` | Octo-H geometry *l*<sub>1</sub>, *l*<sub>2</sub>, *l*<sub>3</sub> (Fig. 2b) | — (예비) |
| `assets/images/thesis-flight-control-structure.png` | Position controller → attitude controller → FTC 포함 allocator (Fig. 3) | README, `docs/sils.md` |
| `assets/images/thesis-motor-fault-injection.png` | 모터 고장 주입 경로 (Fig. 7a) | README, `docs/sils.md` |
| `assets/images/thesis-wind-injection.png` | 바람 주입 경로 (Fig. 7b) | README, `docs/sils.md` |
| `assets/images/thesis-wind-aerodynamic-model.png` | Wind model, 바람 방향, rotor 힘과 모멘트 (Fig. 4) | README, `docs/sils.md` |
| `assets/images/thesis-loc-attitude-saturation.png`, `thesis-loc-position-deviation.png` | Loss-of-control 기준 (Fig. 5) | `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-concept.png` | SPE 생성과 분석 (Fig. 8) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-nominal.png`, `thesis-slice-nominal.png` | SPE와 slice, nominal (Figs. 10–11) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor15-noftc.png`, `thesis-slice-motor15-noftc.png` | 모터 1 & 5, FTC 없음 (Figs. 12–13) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor15-ftc-pid.png`, `thesis-slice-motor15-ftc-pid.png` | 모터 1 & 5, PID with FTC (Figs. 14–15) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-spe-motor78.png`, `thesis-slice-motor78.png` | 모터 7 & 8 (Figs. 16–17) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-framework-overview.png` | GPR surrogate + UCB adaptive sampling 구조 (Fig. 9) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-gt-comparison.png` | Ground truth vs GPR SPE (Fig. 18) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-rmse-mae.png` | Iteration별 RMSE/MAE (Fig. 19) | README, `docs/performance-evaluation.md` |
| `assets/images/thesis-gpr-sampling-evolution.png` | Iteration별 predictive mean, σ, 선택된 시나리오 (Fig. 20) | README, `docs/performance-evaluation.md` |
| `assets/images/hil-indoor-testbed.png` | HIL 및 실내 비행 테스트베드 | README, `docs/hil-indoor-flight.md` |
| `assets/images/attainable-control-set.png` | 고장 / 정상 상태의 ACS | README, `docs/performance-evaluation.md` |

더 이상 문서에서 쓰지 않는 예전 그림(`sils-architecture.png`,
`motor-fault-injection.png`, `wind-disturbance-injection.png`,
`wind-aerodynamic-model.png`, `safety-envelope-*.png`,
`active-sampling-*.png`)은 참고용으로 `assets/images/` 에 남겨 두었습니다.

## 데모 GIF (Demo GIFs)

| 저장소 경로 | 내용 | 사용 위치 |
| --- | --- | --- |
| `assets/demos/sils-automation-demo_1_3_5_fault.gif` | 자동화된 SILS 실행 | README |
| `assets/demos/sils-automation-demo.gif` | 예전 SILS 자동화 녹화 | — |
| `assets/demos/motor-fault-demo.gif` | Simulink scope와 함께 보는 모터 고장 주입 | README |
| `assets/demos/wind-disturbance-demo.gif` | 바람 외란 주입 | README |
| `assets/demos/indoor-flight-demo_1_8_fault.gif` | 모터 1 & 8 고장 실내 비행 | README, `docs/hil-indoor-flight.md` |
| `assets/demos/indoor-flight-demo_3_8fault.gif` | 모터 3 & 8 고장 실내 비행 | README, `docs/hil-indoor-flight.md` |
| `assets/demos/hil-setup-demo.gif` | HIL 테스트 구성 | README, `docs/hil-indoor-flight.md` |
