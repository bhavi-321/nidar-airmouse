#!/usr/bin/env python3
"""Is everything arriving in ROS 2? Run it while scripts/start.sh is running.   python scripts/test_sim.py"""
import pathlib
import sys
import time

import px4_msgs.msg as px4
import rclpy
import sensor_msgs.msg as s
from nav_msgs.msg import Odometry
from rclpy.qos import qos_profile_sensor_data
from rclpy.time import Time
from rosgraph_msgs.msg import Clock
from tf2_ros import Buffer, TransformListener

# topic, type, wanted messages per simulated second (at least 60 % of it)
TOPICS = [('/fmu/out/vehicle_status', px4.VehicleStatus, 1), ('/fmu/out/vehicle_local_position', px4.VehicleLocalPosition, 50),
          ('/fmu/out/failsafe_flags', px4.FailsafeFlags, 1), ('/fmu/out/battery_status', px4.BatteryStatus, 1),
          ('/fmu/out/vehicle_optical_flow', px4.VehicleOpticalFlow, 50), ('/fmu/out/distance_sensor', px4.DistanceSensor, 50),
          ('/mtf01/range', s.Range, 50), ('/nidar/odom', Odometry, 100), ('/scan', s.LaserScan, 10),
          ('/oakd/rgb/image_raw', s.Image, 30), ('/oakd/rgb/camera_info', s.CameraInfo, 30), ('/oakd/depth/image_raw', s.Image, 15),
          ('/oakd/depth/points', s.PointCloud2, 15)]
LIGHT = (pathlib.Path(__file__).parent.parent / 'logs' / 'light.sdf').exists()       # start.sh --light
if LIGHT:
    TOPICS = [(t, m, 5 if t.startswith('/oakd') else r) for t, m, r in TOPICS]
FRAMES = ['rplidar_link', 'oakd_link', 'oakd_rgb_optical_frame', 'flow_link', 'lidar_sensor_link']

rclpy.init()
n, count, clock, bad, few = rclpy.create_node('test_sim'), {}, [], 0, False
n.create_subscription(Clock, '/clock', lambda m: clock.append(m.clock.sec + m.clock.nanosec * 1e-9), qos_profile_sensor_data)
buffer = Buffer()
listener = TransformListener(buffer, n)
for name, msg, _ in TOPICS:
    version = getattr(msg, 'MESSAGE_VERSION', 0) if name.startswith('/fmu') else 0
    n.create_subscription(msg, name + (f'_v{version}' if version else ''), lambda m, k=name: count.__setitem__(k, count.get(k, 0) + 1),
                          qos_profile_sensor_data, raw=True)


def spin(seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        rclpy.spin_once(n, timeout_sec=0.1)


print('listening for 10 s')
spin(3)
count.clear()
clock.clear()
spin(10)
speed = (clock[-1] - clock[0]) / 10 if len(clock) > 1 else 0
for name, _, want in TOPICS:
    rate = count.get(name, 0) / 10 / max(speed, 0.01)
    ok = rate >= 0.6 * want
    lost = not ok and name.startswith('/oakd') and rate >= 0.2 * want       # big messages, the first to get lost on a busy computer
    few |= lost
    bad += not ok and not lost
    print(f"{'ok   ' if ok else 'few  ' if lost else 'WRONG'} {name:34} {rate:6.1f} per second (about {want})")
for frame in ['base_link'] + FRAMES:
    ok = buffer.can_transform('odom', frame, Time())
    bad += not ok
    print(f"{'ok   ' if ok else 'WRONG'} frame odom -> {frame}")
print(f'\nsimulator speed: {100 * speed:.0f} % of real time')
if speed < 0.6:
    print('SLOW: use scripts/start.sh --light without --rviz, or with --no-window, and close other programs.\n'
          "Your own nodes must follow the simulator's clock then (use_sim_time), like examples/hover.py")
bad += speed < (0.1 if LIGHT else 0.5)
if few:
    print('few: the computer is too busy, so some pictures get lost. Leave out --rviz, or use --no-window')
print('Everything arrives.' if not bad else f'{bad} problem(s). See logs/sensors.log and logs/px4.log')
sys.exit(1 if bad else 0)
