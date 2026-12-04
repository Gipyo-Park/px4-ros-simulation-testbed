# SILS와 시나리오 주입 (SILS and Scenario Injection)

이 문서는 SILS 테스트베드의 구성과 모터 고장·바람 주입 방법을 설명합니다.
논문에서 정의한 방법부터 이 저장소의 실제 파일까지 순서대로 정리했습니다.

> 이 저장소는 테스트베드 코드의 snapshot입니다. 논문 실험에는 이후 버전의
> 자동화 스크립트와 Simulink model(`automation_codes_ast`, `data_collection_ast`)을
> 사용했고, 이 파일들은 포함되어 있지 않습니다. Snapshot이 논문과 다른 부분은
> 본문에 따로 표시했습니다.

## 통합 환경 (Integrated Environment)

<img src="../assets/images/thesis-sils-architecture.png" width="100%" alt="SILS architecture">

| 구성 요소 | Component | 저장소 위치 |
| --- | --- | --- |
| Flight-control software | PX4 v1.14.0 (수정) | `PX4_testbed/PX4-Autopilot/` |
| Position controller (MPC) | `airo_control_interface` (ROS, acados) | `catkin_workspace/airo_control_interface/` |
| Physics simulation | Gazebo Classic + PX4 SITL plugin (수정) | `PX4_testbed/PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/` |
| Middleware | MAVLink, MAVROS (수정), MAVProxy | `catkin_workspace/mavros/`, `catkin_workspace/px4_bridge_msgs/` |
| Test management & evaluation | MATLAB/Simulink (ROS Toolbox) | `PX4_testbed/gp_matlab/`, `PX4_testbed/automation_codes*/` |
| Monitoring | QGroundControl | — |

주요 데이터 경로:

- **PX4 ↔ Gazebo**: actuator command를 보내고, 시뮬레이션된 IMU/GPS를 받습니다.
- **PX4 → ROS/Simulink**: MAVROS가 추정 state(`/mavros/local_position/*`)를 publish합니다.
  MAVProxy는 PX4 MAVLink stream(UDP 14550)을 QGroundControl용 14551과
  `px4_bridge_msgs/scripts/mavlink_to_ros.py` 용 14552로 나눕니다. 이 스크립트가
  custom thrust/torque setpoint stream을 `/thrust_vector`, `/torque_vector` 로 다시 publish합니다.
- **Gazebo → Simulink**: `gazebo_ros_communicate_plugin` 이 rotor speed를
  `/my/octocopter3/motor_speed/0..7` (`std_msgs/Float64`)로 publish합니다. FCM 계산에 필요합니다.
- **Simulink → Gazebo**: wind parameter (아래 참고).

### 기체 (Vehicle)

기체는 Octo-H(`octocopter3`)입니다. 질량 19.09 kg, ω<sub>max</sub> = 425.47 rad/s,
motor constant 5.3·10⁻⁴ N/(rad/s)².

| 파일 | 용도 |
| --- | --- |
| `.../sitl_gazebo-classic/models/octocopter3/` | SITL용 Gazebo model |
| `.../sitl_gazebo-classic/models/octocopter3_hitl/` | HITL용 Gazebo model (serial `/dev/ttyACM0`, 921600 baud) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d-posix/airframes/8002_gazebo-classic_octocopter3` | SITL airframe, Octo-H rotor geometry (`CA_ROTOR*`) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe (`SYS_HITL 1`) |
| `PX4-Autopilot/launch/posix_sitl.launch` | 기본값 `vehicle=octocopter3`, `world=windy.world` |

<img src="../assets/images/thesis-octo-h-motor-layout.png" width="30%" alt="Octo-H motor numbering">

모터 1, 2, 4, 5가 outer motor, 모터 3, 6, 7, 8이 inner motor입니다.

### 제어기 (Controllers)

<img src="../assets/images/thesis-flight-control-structure.png" width="100%" alt="Flight-control software structure">

- **PID**: PX4 기본 cascaded position controller. MAVROS(`/mavros/setpoint_position/local`)로
  position setpoint를 받습니다.
- **MPC**: `airo_control_interface`, `controller_type: mpc`, `use_attitude_controller: false`
  (`airo_control/config/gazebo/fsm_gazebo.yaml`). MPC(`airo_control/src/controller/mpc.cpp`, acados)는
  1차 attitude lag를 포함해 position, velocity, roll, pitch를 예측하고, collective thrust와
  roll/pitch command를 `mavros_msgs/AttitudeTarget` 으로 출력합니다. Weight, attitude 제한(±30°),
  time constant는 `airo_control/config/gazebo/mpc_gazebo.yaml` 에 있습니다.
- **Attitude control**: 두 경우 모두 PX4 기본 attitude controller를 사용합니다.

Package에는 다른 controller(backstepping, sliding mode, unified/cascaded MPC,
`/mavros/actuator_control` 을 통한 direct thrust/torque 경로)도 있지만, 논문 결과에는
사용하지 않았습니다.

<a id="motor-fault-injection"></a>

## 모터 고장 주입 (Motor Fault Injection)

<img src="../assets/images/thesis-motor-fault-injection.png" width="100%" alt="Motor fault injection path">

### 방법 (Method)

고장은 선택한 모터의 완전한 출력 상실이며, control allocator에서 출력을 끊습니다
(α<sub>i</sub> = 0). FTC를 사용하면 고장 모터를 뺀 allocation matrix
*B<sub>f</sub> = B·diag(α)* 를 다시 만들고, pseudo-inverse *B<sub>f</sub><sup>†</sup>* 로
thrust와 세 축 torque를 정상 모터에 다시 분배합니다. FTC를 사용하지 않으면 nominal
*B<sup>†</sup>* 를 그대로 씁니다.

### 코드상의 데이터 경로 (Data path in the code)

1. **ROS 입력**: `/mavros/keyboard_command/failure_mode` (`std_msgs/Char`, allocation mode)와
   `/mavros/keyboard_command/failure_number` (`std_msgs/Float32`, 모터 1–8, 0이면 고장 해제).
2. **MAVROS plugin** `catkin_workspace/mavros/mavros_extras/src/plugins/keyboard_command.cpp` 가
   MAVLink `NAMED_VALUE_FLOAT` 을 보냅니다. Name은 mode 문자, value는 모터 번호입니다.
3. **PX4 MAVLink receiver** `src/modules/mavlink/mavlink_receiver.cpp`
   (`handle_message_key_command`)가 uORB topic `key_command` 을 publish합니다.
4. **Relay module** `src/examples/custom_motor_failure_number/` (`rcS` 에서 시작)가
   `custom_motor_failure_number` (`msg/custom_motor_failure_number.msg`)를 publish합니다.
5. **Control allocator** `src/modules/control_allocator/`:
   - `ControlAllocation/ControlAllocationPseudoInverse.cpp`: 고장 모터의 effectiveness
     column을 0으로 만들고 pseudo-inverse를 다시 계산합니다 (FTC).
   - `ControlAllocator.cpp` (`publish_actuator_controls`): reallocation 없이 고장 모터의
     출력만 끊습니다 (failure-unaware).

이 snapshot의 allocation mode (`failure_mode`):

| 값 | 문자 | `ControlAllocationPseudoInverse.cpp` / `ControlAllocator.cpp` 의 동작 |
| --- | --- | --- |
| 101 | `e` | Failure-aware reallocation. 고장이 누적되고 yaw 유지 (논문의 "with FTC") |
| 102 | `f` | 단일 고장에 대해 yaw row를 제거한 failure-aware reallocation |
| 그 외 | — | 출력만 끊고 nominal allocation 유지 (논문의 "without FTC") |

> 이 snapshot의 자동화 스크립트와 GUI는 102를 "No FTC"로 표시합니다
> (`automation_codes/NoFTC_MotorFault.sh`, `automation_codes_gui/build_sils_session.sh`,
> `GUI_SILS.mlapp`). 위 표처럼 102는 failure-unaware가 아니라 yaw를 포기하는
> reallocation입니다.

관련된 다른 파일:

- `src/modules/mavlink/streams/CUSTOM_VEHICLE_THRUST_SETPOINT.hpp`,
  `CUSTOM_VEHICLE_TORQUE_SETPOINT.hpp`, `ACTUATOR_CONTROL_TARGET.hpp`: 평가에 쓰는
  thrust/torque setpoint용 새 MAVLink stream.
- Control allocator의 `module.yaml`: `CA_METHOD` 기본값을 0 (pseudo-inverse)으로 변경.

**Legacy (사용하지 않음):** Gazebo 쪽 고장 경로도 남아 있습니다.
`/motor_failure/motor_number{,1,2,3}` → `gazebo_motor_failure_plugin` →
`gazebo_motor_model` (joint velocity를 0으로 설정). 이 topic을 publish하는 스크립트는
없습니다. `PWMSim` 도 `custom_motor_failure_number` 를 subscribe하지만 고장 로직은
주석 처리되어 있습니다.

## 바람 외란 주입 (Wind Disturbance Injection)

<img src="../assets/images/thesis-wind-injection.png" width="100%" alt="Wind injection path">

### 방법 (Method)

- **Steady wind**: 일정한 mean *w̄*.
- **Turbulent wind**: 축마다, step마다 *ζ<sub>i</sub> ~ N(w̄<sub>i</sub>, σ<sub>w</sub><sup>2</sup>)* 를
  샘플링하고 ±*w<sub>max,i</sub>* 로 제한합니다. 논문 실험은
  σ<sub>w</sub><sup>2</sup> = 5 m²/s², *w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s를
  사용했습니다 (결과 폴더 이름의 "Normal Max5 Var5").

<img src="../assets/images/thesis-wind-aerodynamic-model.png" width="100%" alt="Wind model, wind directions, and rotor aerodynamic model">

기체는 원점에서 +x 방향을 보고 hover하고, 각 grid point의 mean wind는 그 점에서
기체 쪽으로 붑니다. 따라서 *w̄<sub>x</sub>* 는 앞뒤 방향(longitudinal) 바람,
*w̄<sub>y</sub>* 는 crosswind입니다.

### 코드상의 데이터 경로 (Data path in the code)

1. **Simulink** (`gp_matlab/data_collection.slx`, ROS Toolbox publish block)가
   `geometry_msgs/Vector3` topic을 publish합니다.
   - `/wind_normal_distribution_Mean_Max_Variance_{X,Y,Z}_pub` (x = mean, y = max, z = variance)
   - `/wind_normal_distribution_XYZ_Direction_pub`
   - `/wind_gust_pub`

   자동화 스크립트가 시나리오마다 `set_param` 으로 이 block 값을 설정합니다.
2. **Gazebo wind plugin** `.../sitl_gazebo-classic/src/gazebo_wind_plugin.cpp`
   (ROS 포함 빌드, `BUILD_ROS_PLUGINS ON`)가 이 parameter로 매 step 바람을 샘플링하고
   `~/world_wind` 로 publish합니다. Gust topic이 설정되어 있으면 그 값이 우선하고,
   없으면 SDF의 wind 설정을 씁니다.
3. **Motor model** `.../sitl_gazebo-classic/src/gazebo_motor_model.cpp`
   (`WindVelocityCallback`)가 각 rotor에 상대 기류를 적용합니다 (thrust 변화, rotor drag,
   rolling moment).

World: `worlds/windy.world` (자동화에서 사용), wind plugin을 추가한 `worlds/empty.world`.

`catkin_workspace/my_wind_pkg` 에는 같은 topic을 publish하는 간단한 ROS publisher 두 개가
있습니다. 0 값만 publish하는 plugin 테스트용이며, campaign 중에 실행하면 Simulink와
충돌합니다.

## 자동화 흐름 (Automation Workflow)

시나리오마다 (논문 절차):

1. 시뮬레이션을 시작하고 목표 hover 위치(20 m)로 비행합니다.
2. 모터 고장을 주입한 뒤 바람을 주입합니다.
3. 바람 주입 시점부터 정해진 시간 동안 데이터를 수집합니다.
4. 지표(*e<sub>max</sub>*, FCM<sub>min</sub>)를 계산하고 저장합니다.
5. 모든 프로그램을 종료하고 초기화합니다.

이 snapshot의 구현:

| 파일 | 역할 |
| --- | --- |
| `gp_matlab/katech_automation.m` | 41 × 41 wind grid를 반복. 시나리오마다 고장 설정 기록, 프로세스 시작, 바람 설정, 대기, 지표 추출, `.mat` 결과와 heatmap 저장 |
| `automation_codes/set_automation_env.sh` | PX4 SITL(`make px4_sitl gazebo-classic_octocopter3__windy`), MAVROS, offboard setpoint와 arming, MAVProxy, PX4 bridge 시작 |
| `automation_codes/open_roscore_for_simulink.sh` | Simulink model용 `roscore` 시작 |
| `automation_codes/open_FTC_MotorFault_terminal.sh`, `open_NoFTC_MotorFault_terminal.sh` | Failure mode와 모터 번호 publish (위의 102 관련 설명 참고) |
| `automation_codes/close_terminal.sh` | 다음 시나리오 전에 모든 프로세스 종료 |
| `automation_codes_gui/` | GUI에서 단일 시나리오를 실행하는 tmux 기반 스크립트와 `GUI_SILS.mlapp` |

스크립트는 원래 연구실 PC의 경로(`~/PX4_testbed`, `~/catkin_ws`)를 가정합니다.
사용 전에 경로를 맞춰 주세요.

SILS를 수동으로 시작하는 일반적인 방법 (Ubuntu 20.04, ROS Noetic):

```bash
cd PX4_testbed/PX4-Autopilot
make px4_sitl gazebo-classic_octocopter3__windy
```
