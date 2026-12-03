# HIL and Indoor Flight Experiments

<img src="../assets/images/thesis-indoor-flight-test.png" width="100%" alt="Indoor flight test and environment">

## Experimental Setup

The SILS results were validated on a scaled-down vehicle with the same motor
arrangement as the Octo-H.

| Item | Hardware / software |
| --- | --- |
| Flight controller | Holybro Pixhawk 4 running the same modified PX4 |
| Onboard computer | NVIDIA Jetson Xavier NX |
| Propulsion | X2212 KV980 motors, XRotor 20A ESCs, 9045 two-blade propellers, 4S2P battery |
| Failure injection | Arduino Mega 2560 + solid-state relay cutting the PWM of the selected motors |
| Positioning | OptiTrack motion capture |
| Ground station | Same ROS / MAVLink / MATLAB-Simulink / QGroundControl setup as the SILS |
| Other | Industrial fan for wind, thrust-measurement setup |

## Results

The vehicle hovered at 1 m while motors 1 & 5 (outer) or motors 7 & 8 (inner)
were failed, with wind from the fan.

| Failure | FCM<sub>min</sub> | *e<sub>max</sub>* |
| --- | --- | --- |
| Outer motors 1 & 5 | 0.24 | 1.16 m |
| Inner motors 7 & 8 | 0.87 | 0.23 m |

As in the simulation, the outer-motor failure leaves far less controllability
margin and a larger tracking error than the inner-motor failure.

## Demo Media

| GIF | Content |
| --- | --- |
| [`indoor-flight-demo_1_8_fault.gif`](../assets/demos/indoor-flight-demo_1_8_fault.gif) | Indoor flight with motors 1 & 8 failed |
| [`indoor-flight-demo_3_8fault.gif`](../assets/demos/indoor-flight-demo_3_8fault.gif) | Indoor flight with motors 3 & 8 failed |
| [`hil-setup-demo.gif`](../assets/demos/hil-setup-demo.gif) | HIL test setup |

## Related Configuration in This Repository

| File | Purpose |
| --- | --- |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/1003_octocopter3_h.hil` | HIL airframe (`SYS_HITL 1`) |
| `PX4-Autopilot/ROMFS/px4fmu_common/init.d/airframes/8002_octocopter3_h_real_flight` | Real-flight airframe for the Octo-H layout |
| `.../sitl_gazebo-classic/models/octocopter3_hitl/`, `worlds/hitl_octocopter3.world` | Gazebo model and world for HIL |
| `PX4-Autopilot/boards/px4/fmu-v5/` | Pixhawk 4 board configuration |
| `gp_matlab/data_collection_HILS.slx`, `gp_matlab/katech_automation_HILS.m` | Simulink model and automation script variant for HIL |
