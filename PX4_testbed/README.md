# PX4 Testbed Directory Guide

This directory contains the PX4/Gazebo side of the octocopter SILS/HIL testbed,
the automation scripts, and the MATLAB/Simulink evaluation tools. It lists the
project-specific additions and modifications rather than every upstream file.
For how the pieces work together, see [`docs/sils.md`](../docs/sils.md).

> This is a snapshot of the testbed code. The thesis campaign used a later
> revision of the automation scripts and Simulink model, which is not included.

## Main Components

| Path | Role | Status |
| --- | --- | --- |
| `PX4-Autopilot/` | PX4 v1.14.0 firmware with project modifications (vendored, not a submodule) | Modified upstream |
| `PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/` | Gazebo Classic plugins, worlds, and the Octo-H models | Modified upstream |
| `gp_surrogate/` | GPR surrogate + UCB adaptive sampling, SPE datasets, GPR results | Project-specific |
| `gp_matlab/` | Automation script and Simulink data-collection model (FCM and tracking error) | Project-specific |
| `automation_codes/` | Shell scripts that start/stop PX4, MAVROS, MAVProxy, and the failure commands per scenario | Project-specific |
| `automation_codes_gui/` | tmux-based scripts and `GUI_SILS.mlapp` for running scenarios from a GUI | Project-specific |
| `octocopter_matlab/octocopter_ACS/` | Attainable control set analysis (`plot_ACS*.m`) | Project-specific |
| `octocopter_matlab/Octocopter-Model-main/` | Octocopter dynamics model (third party, see its LICENSE) | Upstream |
| `octocopter_matlab/drone_metric_matlab/` | Experimental metric/prediction workspace (Simulink Coder ROS nodes, PatchTST prediction scripts) | Legacy, not used for the thesis |
| `Filehistory` | Development notes on the PX4 modifications (Korean) | Notes |
| `Troubleshooting` | Recorded setup and build errors with fixes | Notes |

Not related to this testbed: `automation_codes/lee/` (scripts from another
project) and `octocopter_matlab/octocopter_maybe_spec/`.

## PX4 Modifications

Paths below are relative to `PX4-Autopilot/`.

### Motor failure and FTC

| Path | Change |
| --- | --- |
| `src/modules/mavlink/mavlink_receiver.cpp`, `.h` | `handle_message_key_command`: MAVLink `NAMED_VALUE_FLOAT` → uORB `key_command`; also `SET_ACTUATOR_CONTROL_TARGET` handling |
| `src/examples/custom_motor_failure_number/` | New module: relays `key_command` to `custom_motor_failure_number` (started from `rcS`) |
| `msg/custom_motor_failure_number.msg`, `msg/key_command.msg` | New uORB messages |
| `src/modules/control_allocator/ControlAllocation/ControlAllocationPseudoInverse.cpp`, `.hpp` | Failure-aware reallocation: zeroes the failed motors' effectiveness columns and recomputes the pseudo-inverse (FTC) |
| `src/modules/control_allocator/ControlAllocator.cpp`, `.hpp` | Cuts the failed motors' outputs without reallocation (failure-unaware) |
| `src/modules/control_allocator/module.yaml` | `CA_METHOD` default changed to 0 (pseudo-inverse) |

The `failure_mode` values (101, 102, …) are described in
[`docs/sils.md`](../docs/sils.md#motor-fault-injection).

### Data streams for evaluation

| Path | Change |
| --- | --- |
| `src/modules/mavlink/streams/CUSTOM_VEHICLE_THRUST_SETPOINT.hpp`, `CUSTOM_VEHICLE_TORQUE_SETPOINT.hpp`, `ACTUATOR_CONTROL_TARGET.hpp` | New MAVLink streams (configured in `mavlink_main.cpp`, rate raised in `ROMFS/.../px4-rc.mavlink`) |
| `msg/VehicleThrustSetpointOffboard.msg`, `msg/VehicleTorqueSetpointOffboard.msg`, `msg/actuator_controls.msg` | New uORB messages for the offboard thrust/torque path |

### Vehicle, boards, and launch

| Path | Change |
| --- | --- |
| `ROMFS/px4fmu_common/init.d-posix/airframes/8002_gazebo-classic_octocopter3` | SITL airframe for the Octo-H |
| `ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe |
| `ROMFS/px4fmu_common/init.d/airframes/8002_octocopter3_h_real_flight` | Real-flight airframe |
| `boards/px4/sitl/default.px4board` | Enables the custom modules; `CONFIG_BOARD_NOLOCKSTEP=y` |
| `boards/px4/fmu-v5/` and other `boards/` entries | Board configurations for Pixhawk hardware |
| `launch/posix_sitl.launch` | Defaults to `vehicle=octocopter3`, `world=windy.world` |

## Gazebo Modifications

Paths below are relative to `PX4-Autopilot/Tools/simulation/gazebo-classic/sitl_gazebo-classic/`.

| Path | Change |
| --- | --- |
| `src/gazebo_wind_plugin.cpp`, `include/gazebo_wind_plugin.h` | Wind from ROS topics: mean/max/variance per axis, direction, gust; per-step normal sampling |
| `src/gazebo_motor_model.cpp`, `include/gazebo_motor_model.h` | Applies the wind to each rotor; legacy motor-failure subscriptions |
| `src/gazebo_ros_communicate_plugin.cpp`, `include/gazebo_ros_communicate_plugin.h` | New: publishes rotor speeds `/my/<model>/motor_speed/<n>` for the FCM |
| `src/gazebo_motor_failure_plugin.cpp`, `include/gazebo_motor_failure_plugin.h` | ROS 1 port of the motor-failure plugin (legacy path, not used) |
| `CMakeLists.txt` | `BUILD_ROS_PLUGINS ON`; the wind plugin is built with ROS |
| `models/octocopter3/` | Octo-H SITL model (19.09 kg, ω<sub>max</sub> = 425.47 rad/s) |
| `models/octocopter3_hitl/` | Octo-H HIL model |
| `worlds/windy.world`, `worlds/empty.world`, `worlds/hitl_octocopter3.world` | Worlds with the wind plugin / for HIL |

## Data Flow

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

## Upstream Source

The PX4 source tree originates from
[PX4/PX4-Autopilot](https://github.com/PX4/PX4-Autopilot) v1.14.0 and the Gazebo
plugins from [PX4/PX4-SITL_gazebo-classic](https://github.com/PX4/PX4-SITL_gazebo-classic).
Refer to them for the original licenses and documentation.
