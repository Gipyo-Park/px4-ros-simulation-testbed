# HIL 및 실내 비행 실험 (HIL and Indoor Flight Experiments)

<img src="../assets/images/hil-indoor-testbed.png" width="100%" alt="HIL and indoor flight testbed">

## 실험 구성 (Experimental Setup)

Octo-H와 모터 배치가 같은 축소 기체로 SILS 결과를 검증했습니다.

| 항목 | Hardware / software |
| --- | --- |
| Flight controller | 같은 수정 PX4를 올린 Holybro Pixhawk 4 |
| Onboard computer | NVIDIA Jetson Xavier NX |
| 추진계 (Propulsion) | X2212 KV980 motor, XRotor 20A ESC, 9045 2-blade propeller, 4S2P battery |
| 고장 주입 (Failure injection) | Arduino Mega 2560 + solid-state relay로 선택한 모터의 PWM 차단 |
| 위치 측정 (Positioning) | OptiTrack motion capture |
| Ground station | SILS와 같은 ROS / MAVLink / MATLAB-Simulink / QGroundControl 구성 |
| 기타 | 바람용 산업용 선풍기, thrust 측정 장치 |

## 결과 (Results)

기체가 1 m에서 hover하는 동안 모터 1 & 5 (outer) 또는 모터 7 & 8 (inner)을 고장 내고,
선풍기로 바람을 주었습니다.

| Failure | FCM<sub>min</sub> | *e<sub>max</sub>* |
| --- | --- | --- |
| Outer motor 1 & 5 | 0.24 | 1.16 m |
| Inner motor 7 & 8 | 0.87 | 0.23 m |

시뮬레이션과 마찬가지로, outer motor 고장이 inner motor 고장보다 controllability
margin이 훨씬 작고 tracking error가 큽니다.

## 데모 영상 (Demo Media)

| GIF | 내용 |
| --- | --- |
| [`indoor-flight-demo_1_8_fault.gif`](../assets/demos/indoor-flight-demo_1_8_fault.gif) | 모터 1 & 8 고장 실내 비행 |
| [`indoor-flight-demo_3_8fault.gif`](../assets/demos/indoor-flight-demo_3_8fault.gif) | 모터 3 & 8 고장 실내 비행 |
| [`hil-setup-demo.gif`](../assets/demos/hil-setup-demo.gif) | HIL 테스트 구성 |

## 저장소 내 관련 설정 (Related Configuration)

| 파일 | 용도 |
| --- | --- |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe (`SYS_HITL 1`) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/8002_octocopter3_h_real_flight` | Octo-H 배치의 실비행용 airframe |
| `.../sitl_gazebo-classic/models/octocopter3_hitl/`, `worlds/hitl_octocopter3.world` | HIL용 Gazebo model과 world |
| `PX4-Autopilot/boards/px4/fmu-v5/` | Pixhawk 4 board 설정 |
| `gp_matlab/data_collection_HILS.slx`, `gp_matlab/katech_automation_HILS.m` | HIL용 Simulink model과 자동화 스크립트 |
