# PX4 Testbed 폴더 가이드 (Directory Guide)

이 폴더에는 옥토콥터 SILS/HIL 테스트베드의 PX4/Gazebo 부분, 자동화 스크립트,
MATLAB/Simulink 평가 도구가 들어 있습니다. Upstream 파일 전체가 아니라 이 프로젝트에서
추가하거나 수정한 부분만 정리했습니다. 구성 요소들이 어떻게 함께 동작하는지는
[`docs/sils.md`](../docs/sils.md) 를 참고하세요.

> 이 폴더는 테스트베드 코드의 snapshot입니다. 논문 실험에는 이후 버전의 자동화
> 스크립트와 Simulink model을 사용했고, 그 파일들은 포함되어 있지 않습니다.

## 주요 구성 요소 (Main Components)

| 경로 | 역할 | 상태 |
| --- | --- | --- |
| `PX4-Autopilot/` | 프로젝트 수정이 들어간 PX4 v1.14.0 펌웨어 (vendored, submodule 아님) | Upstream 수정 |
| `PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/` | Gazebo Classic plugin, world, Octo-H model | Upstream 수정 |
| `gp_surrogate/` | GPR surrogate + UCB adaptive sampling, SPE dataset, GPR 결과 | 자체 개발 |
| `gp_matlab/` | 자동화 스크립트와 Simulink 데이터 수집 model (FCM, tracking error) | 자체 개발 |
| `automation_codes/` | 시나리오마다 PX4, MAVROS, MAVProxy, 고장 명령을 시작/종료하는 shell 스크립트 | 자체 개발 |
| `automation_codes_gui/` | GUI에서 시나리오를 실행하는 tmux 기반 스크립트와 `GUI_SILS.mlapp` | 자체 개발 |
| `octocopter_matlab/octocopter_ACS/` | Attainable control set 분석 (`plot_ACS*.m`) | 자체 개발 |
| `octocopter_matlab/Octocopter-Model-main/` | 옥토콥터 동역학 model (third party, LICENSE 참고) | Upstream |
| `octocopter_matlab/drone_metric_matlab/` | 실험용 metric/prediction 작업 공간 (Simulink Coder ROS node, PatchTST 예측 스크립트) | Legacy, 논문에 사용하지 않음 |
| `Filehistory` | PX4 수정 내역 개발 메모 (한국어) | 메모 |
| `Troubleshooting` | 설치·빌드 오류와 해결 방법 기록 | 메모 |

이 테스트베드와 관련 없는 폴더: `automation_codes/lee/` (다른 프로젝트 스크립트),
`octocopter_matlab/octocopter_maybe_spec/`.

## PX4 수정 사항 (PX4 Modifications)

아래 경로는 `PX4-Autopilot/` 기준입니다.

### 모터 고장과 FTC (Motor failure and FTC)

| 경로 | 변경 내용 |
| --- | --- |
| `src/modules/mavlink/mavlink_receiver.cpp`, `.h` | `handle_message_key_command`: MAVLink `NAMED_VALUE_FLOAT` → uORB `key_command`. `SET_ACTUATOR_CONTROL_TARGET` 처리도 포함 |
| `src/examples/custom_motor_failure_number/` | 새 module: `key_command` 을 `custom_motor_failure_number` 로 전달 (`rcS` 에서 시작) |
| `msg/custom_motor_failure_number.msg`, `msg/key_command.msg` | 새 uORB message |
| `src/modules/control_allocator/ControlAllocation/ControlAllocationPseudoInverse.cpp`, `.hpp` | Failure-aware reallocation: 고장 모터의 effectiveness column을 0으로 만들고 pseudo-inverse를 다시 계산 (FTC) |
| `src/modules/control_allocator/ControlAllocator.cpp`, `.hpp` | Reallocation 없이 고장 모터의 출력만 차단 (failure-unaware) |
| `src/modules/control_allocator/module.yaml` | `CA_METHOD` 기본값을 0 (pseudo-inverse)으로 변경 |

`failure_mode` 값(101, 102, …)의 의미는
[`docs/sils.md`](../docs/sils.md#motor-fault-injection) 에 정리되어 있습니다.

### 평가용 데이터 stream (Data streams for evaluation)

| 경로 | 변경 내용 |
| --- | --- |
| `src/modules/mavlink/streams/CUSTOM_VEHICLE_THRUST_SETPOINT.hpp`, `CUSTOM_VEHICLE_TORQUE_SETPOINT.hpp`, `ACTUATOR_CONTROL_TARGET.hpp` | 새 MAVLink stream (`mavlink_main.cpp` 에서 설정, `ROMFS/.../px4-rc.mavlink` 에서 rate 상향) |
| `msg/VehicleThrustSetpointOffboard.msg`, `msg/VehicleTorqueSetpointOffboard.msg`, `msg/actuator_controls.msg` | Offboard thrust/torque 경로용 새 uORB message |

### 기체, board, launch (Vehicle, boards, and launch)

| 경로 | 변경 내용 |
| --- | --- |
| `ROMFS/px4fmu_common/init.d-posix/airframes/8002_gazebo-classic_octocopter3` | Octo-H SITL airframe |
| `ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe |
| `ROMFS/px4fmu_common/init.d/airframes/8002_octocopter3_h_real_flight` | 실비행용 airframe |
| `boards/px4/sitl/default.px4board` | Custom module 활성화, `CONFIG_BOARD_NOLOCKSTEP=y` |
| `boards/px4/fmu-v5/` 및 기타 `boards/` 항목 | Pixhawk hardware용 board 설정 |
| `launch/posix_sitl.launch` | 기본값 `vehicle=octocopter3`, `world=windy.world` |

## Gazebo 수정 사항 (Gazebo Modifications)

아래 경로는 `PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/` 기준입니다.

| 경로 | 변경 내용 |
| --- | --- |
| `src/gazebo_wind_plugin.cpp`, `include/gazebo_wind_plugin.h` | ROS topic으로 바람 설정: 축별 mean/max/variance, 방향, gust. Step마다 normal sampling |
| `src/gazebo_motor_model.cpp`, `include/gazebo_motor_model.h` | 각 rotor에 바람 적용. Legacy 모터 고장 subscription 포함 |
| `src/gazebo_ros_communicate_plugin.cpp`, `include/gazebo_ros_communicate_plugin.h` | 새 plugin: FCM 계산용 rotor speed `/my/<model>/motor_speed/<n>` publish |
| `src/gazebo_motor_failure_plugin.cpp`, `include/gazebo_motor_failure_plugin.h` | 모터 고장 plugin의 ROS 1 port (legacy 경로, 사용하지 않음) |
| `CMakeLists.txt` | `BUILD_ROS_PLUGINS ON`, wind plugin을 ROS와 함께 빌드 |
| `models/octocopter3/` | Octo-H SITL model (19.09 kg, ω<sub>max</sub> = 425.47 rad/s) |
| `models/octocopter3_hitl/` | Octo-H HIL model |
| `worlds/windy.world`, `worlds/empty.world`, `worlds/hitl_octocopter3.world` | Wind plugin 포함 world / HIL용 world |

## 데이터 흐름 (Data Flow)

```mermaid
flowchart LR
    SL["MATLAB/Simulink<br/>automation + evaluation"] -- "wind parameters (ROS)" --> WP["Gazebo wind plugin"]
    FI["Failure command<br/>(ROS topic)"] --> MR["MAVROS keyboard_command"]
    MR -- "MAVLink" --> PX["PX4: mavlink_receiver → uORB<br/>→ control allocator (FTC)"]
    CTRL["Position controller<br/>PX4 PID or ROS MPC"] --> PX
    PX -- "actuator commands" --> GZ["Gazebo Octo-H"]
    WP --> GZ
    GZ -- "IMU/GPS" --> PX
    PX -- "state (MAVROS)" --> SL
    GZ -- "rotor speeds" --> SL
    SL --> M["e_max, FCM_min"]
```

## Upstream 출처 (Upstream Source)

PX4 source tree는 [PX4/PX4-Autopilot](https://github.com/PX4/PX4-Autopilot) v1.14.0,
Gazebo plugin은 [PX4/PX4-SITL_gazebo-classic](https://github.com/PX4/PX4-SITL_gazebo-classic)
에서 왔습니다. 원본 라이선스와 문서는 각 저장소를 참고하세요.
