# SILS and Scenario Injection

This page explains how the SILS testbed is put together and how motor failures
and wind are injected, from the method (as defined in the thesis) down to the
files in this repository.

> The repository is a snapshot of the testbed code. The thesis campaign used a
> later revision of the automation scripts and Simulink model
> (`automation_codes_ast`, `data_collection_ast`), which are not included.
> Where the snapshot differs from the thesis, this page says so.

## Integrated Environment

<img src="../assets/images/thesis-sils-architecture.png" width="100%" alt="SILS architecture">

| Part | Component | Where in this repository |
| --- | --- | --- |
| Flight-control software | PX4 v1.14.0 (modified) | `PX4_testbed/PX4-Autopilot/` |
| Position controller (MPC) | `airo_control_interface` (ROS, acados) | `catkin_workspace/airo_control_interface/` |
| Physics simulation | Gazebo Classic with PX4 SITL plugins (modified) | `PX4_testbed/PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/` |
| Middleware | MAVLink, MAVROS (modified), MAVProxy | `catkin_workspace/mavros/`, `catkin_workspace/px4_bridge_msgs/` |
| Test management and evaluation | MATLAB/Simulink (ROS Toolbox) | `PX4_testbed/gp_matlab/`, `PX4_testbed/automation_codes*/` |
| Monitoring | QGroundControl | — |

Main data paths:

- **PX4 ↔ Gazebo**: actuator commands out, simulated IMU/GPS back.
- **PX4 → ROS/Simulink**: MAVROS publishes the estimated state
  (`/mavros/local_position/*`). MAVProxy splits the PX4 MAVLink stream
  (UDP 14550) into 14551 for QGroundControl and 14552 for
  `px4_bridge_msgs/scripts/mavlink_to_ros.py`, which republishes the custom
  thrust/torque setpoint streams as `/thrust_vector` and `/torque_vector`.
- **Gazebo → Simulink**: `gazebo_ros_communicate_plugin` publishes the rotor
  speeds as `/my/octocopter3/motor_speed/0..7` (`std_msgs/Float64`), which the
  FCM calculation needs.
- **Simulink → Gazebo**: wind parameters (see below).

### Vehicle

The vehicle is the Octo-H (`octocopter3`): 19.09 kg, ω<sub>max</sub> = 425.47 rad/s,
motor constant 5.3·10⁻⁴ N/(rad/s)².

| File | Purpose |
| --- | --- |
| `.../sitl_gazebo-classic/models/octocopter3/` | Gazebo model for SITL |
| `.../sitl_gazebo-classic/models/octocopter3_hitl/` | Gazebo model for HITL (serial `/dev/ttyACM0`, 921600 baud) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d-posix/airframes/8002_gazebo-classic_octocopter3` | SITL airframe, Octo-H rotor geometry (`CA_ROTOR*`) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe (`SYS_HITL 1`) |
| `PX4-Autopilot/launch/posix_sitl.launch` | Defaults to `vehicle=octocopter3`, `world=windy.world` |

<img src="../assets/images/thesis-octo-h-motor-layout.png" width="30%" alt="Octo-H motor numbering">

Motors 1, 2, 4, 5 are the outer motors and motors 3, 6, 7, 8 the inner motors.

### Controllers

<img src="../assets/images/thesis-flight-control-structure.png" width="100%" alt="Flight-control software structure">

- **PID**: the stock PX4 cascaded position controller. The vehicle receives
  position setpoints from MAVROS (`/mavros/setpoint_position/local`).
- **MPC**: `airo_control_interface` with `controller_type: mpc` and
  `use_attitude_controller: false` (`airo_control/config/gazebo/fsm_gazebo.yaml`).
  The MPC (`airo_control/src/controller/mpc.cpp`, acados) predicts position,
  velocity, roll, and pitch with first-order attitude lags and outputs collective
  thrust and roll/pitch commands as `mavros_msgs/AttitudeTarget`. Weights, attitude
  limits (±30°), and time constants are in `airo_control/config/gazebo/mpc_gazebo.yaml`.
- **Attitude control**: the stock PX4 attitude controller in both cases.

The package also contains other controllers (backstepping, sliding mode,
unified/cascaded MPC, and a direct thrust/torque path through
`/mavros/actuator_control`); they were not used for the thesis results.

## Motor Fault Injection

<img src="../assets/images/thesis-motor-fault-injection.png" width="100%" alt="Motor fault injection path">

### Method

A failure is the complete loss of the selected motors. Its outputs are cut
(α<sub>i</sub> = 0) in the control allocator. With FTC the allocation matrix is
rebuilt without the failed motors, *B<sub>f</sub> = B·diag(α)*, and the pseudo-inverse
*B<sub>f</sub><sup>†</sup>* reallocates thrust and all three torques to the healthy
motors. Without FTC the nominal *B<sup>†</sup>* is kept.

### Data path in the code

1. **ROS input**: `/mavros/keyboard_command/failure_mode` (`std_msgs/Char`, the
   allocation mode) and `/mavros/keyboard_command/failure_number`
   (`std_msgs/Float32`, motor 1–8; 0 clears the failure).
2. **MAVROS plugin** `catkin_workspace/mavros/mavros_extras/src/plugins/keyboard_command.cpp`
   sends a MAVLink `NAMED_VALUE_FLOAT` whose name is the mode character and whose value is the motor number.
3. **PX4 MAVLink receiver** `src/modules/mavlink/mavlink_receiver.cpp`
   (`handle_message_key_command`) publishes the uORB topic `key_command`.
4. **Relay module** `src/examples/custom_motor_failure_number/` (started from `rcS`)
   publishes `custom_motor_failure_number` (`msg/custom_motor_failure_number.msg`).
5. **Control allocator** `src/modules/control_allocator/`:
   - `ControlAllocation/ControlAllocationPseudoInverse.cpp` zeroes the failed
     motor's effectiveness column and recomputes the pseudo-inverse (FTC).
   - `ControlAllocator.cpp` (`publish_actuator_controls`) cuts the failed motor's
     output without reallocation (failure-unaware).

Allocation modes in this snapshot (`failure_mode`):

| Value | Char | Behaviour in `ControlAllocationPseudoInverse.cpp` / `ControlAllocator.cpp` |
| --- | --- | --- |
| 101 | `e` | Failure-aware reallocation; failures accumulate; yaw kept (the thesis "with FTC") |
| 102 | `f` | Failure-aware reallocation of a single failure with the yaw row removed |
| other | — | Output cut, nominal allocation (the thesis "without FTC") |

> In this snapshot the automation scripts and GUI label 102 as "No FTC"
> (`automation_codes/NoFTC_MotorFault.sh`, `automation_codes_gui/build_sils_session.sh`,
> `GUI_SILS.mlapp`). As the table shows, 102 is a yaw-abandoning reallocation, not
> the failure-unaware case.

Other files involved:

- `src/modules/mavlink/streams/CUSTOM_VEHICLE_THRUST_SETPOINT.hpp`,
  `CUSTOM_VEHICLE_TORQUE_SETPOINT.hpp`, `ACTUATOR_CONTROL_TARGET.hpp`: new MAVLink
  streams for the thrust/torque setpoints used in evaluation.
- `module.yaml` of the control allocator: `CA_METHOD` default changed to 0 (pseudo-inverse).

**Legacy (not used):** a Gazebo-side failure path also exists:
`/motor_failure/motor_number{,1,2,3}` → `gazebo_motor_failure_plugin` →
`gazebo_motor_model` (sets the joint velocity to zero). No script publishes these
topics. `PWMSim` subscribes to `custom_motor_failure_number` but its failure
logic is commented out.

## Wind Disturbance Injection

<img src="../assets/images/thesis-wind-injection.png" width="100%" alt="Wind injection path">

### Method

- **Steady wind**: constant mean *w̄*.
- **Turbulent wind**: per axis and per step, *ζ<sub>i</sub> ~ N(w̄<sub>i</sub>, σ<sub>w</sub><sup>2</sup>)*,
  clipped to ±*w<sub>max,i</sub>*. The thesis campaign used
  σ<sub>w</sub><sup>2</sup> = 5 m²/s² and *w<sub>max,i</sub>* = |*w̄<sub>i</sub>*| + 5 m/s
  ("Normal Max5 Var5" in the result folder names).

<img src="../assets/images/thesis-wind-aerodynamic-model.png" width="100%" alt="Wind model, wind directions, and rotor aerodynamic model">

The vehicle hovers at the origin facing +x, and each grid point's mean wind blows
from that point toward the vehicle, so *w̄<sub>x</sub>* is longitudinal (head/tail)
wind and *w̄<sub>y</sub>* is crosswind.

### Data path in the code

1. **Simulink** (`gp_matlab/data_collection.slx`, ROS Toolbox publish blocks) publishes
   `geometry_msgs/Vector3` topics:
   - `/wind_normal_distribution_Mean_Max_Variance_{X,Y,Z}_pub` (x = mean, y = max, z = variance)
   - `/wind_normal_distribution_XYZ_Direction_pub`
   - `/wind_gust_pub`
   The automation script sets these block values with `set_param` for each scenario.
2. **Gazebo wind plugin** `.../sitl_gazebo-classic/src/gazebo_wind_plugin.cpp`
   (ROS-enabled build, `BUILD_ROS_PLUGINS ON`) samples the wind from these
   parameters every step and publishes it on `~/world_wind`. If the gust topic is
   set it overrides; otherwise the SDF wind settings are used.
3. **Motor model** `.../sitl_gazebo-classic/src/gazebo_motor_model.cpp`
   (`WindVelocityCallback`) applies the relative airflow to each rotor (thrust
   change, rotor drag, and rolling moment).

Worlds: `worlds/windy.world` (used by the automation) and `worlds/empty.world`
with the wind plugin added.

`catkin_workspace/my_wind_pkg` contains two simple ROS publishers for the same
topics. They publish zero values and are used only for testing the plugin;
running them during a campaign would conflict with Simulink.

## Automation Workflow

Per scenario (thesis procedure):

1. Start the simulation and fly to the target hover position (20 m).
2. Inject the motor failure, then the wind.
3. Collect data for a fixed duration from the wind-injection step.
4. Compute and save the metrics (*e<sub>max</sub>*, FCM<sub>min</sub>).
5. Terminate and reset all programs.

Implementation in this snapshot:

| File | Role |
| --- | --- |
| `gp_matlab/katech_automation.m` | Loops over the 41 × 41 wind grid; for each scenario writes the failure configuration, starts the processes, sets the wind, waits, extracts the metrics, and saves `.mat` results and heatmaps |
| `automation_codes/set_automation_env.sh` | Starts PX4 SITL (`make px4_sitl gazebo-classic_octocopter3__windy`), MAVROS, offboard setpoints and arming, MAVProxy, and the PX4 bridge |
| `automation_codes/open_roscore_for_simulink.sh` | Starts `roscore` for the Simulink model |
| `automation_codes/open_FTC_MotorFault_terminal.sh`, `open_NoFTC_MotorFault_terminal.sh` | Publish the failure mode and motor numbers (see the note on 102 above) |
| `automation_codes/close_terminal.sh` | Terminates all processes before the next scenario |
| `automation_codes_gui/` | tmux-based scripts and `GUI_SILS.mlapp` for running single scenarios from a GUI |

The scripts assume the original lab machine layout (`~/PX4_testbed`,
`~/catkin_ws`); adjust the paths before use.

Typical manual start of the SILS (Ubuntu 20.04, ROS Noetic):

```bash
cd PX4_testbed/PX4-Autopilot
make px4_sitl gazebo-classic_octocopter3__windy
```
