"""Gazebo's sensors, PX4's position and all sensor frames in ROS 2. scripts/start_config.sh runs this."""
import os

import yaml
from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.conditions import IfCondition
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node


def generate_launch_description():
    share, sim = get_package_share_directory('nidar_sim'), {'use_sim_time': True}
    with open(os.path.join(share, 'config', 'sensors.yaml')) as f:
        s = yaml.safe_load(f)
    lidar, cam, mtf = s['rplidar_c1'], s['oakd_lite'], s['mtf01']
    x, y, z = mtf['xyz']
    frames = [('base_link', lidar['frame'], lidar['xyz'], lidar['rpy']),
              ('base_link', cam['frame'], cam['xyz'], cam['rpy']),
              (cam['frame'], 'oakd_rgb_optical_frame', (0, 0, 0), (-1.5707963, 0, -1.5707963)),     # z forward, x right
              ('base_link', 'flow_link', (x, y, z), (0, 0, 0)),
              ('base_link', 'lidar_sensor_link', (x, y, z + 0.01), (0, 1.5707963, 0))]              # x points down
    return LaunchDescription([
        DeclareLaunchArgument('rviz', default_value='false'),
        Node(package='ros_gz_bridge', executable='parameter_bridge', name='gazebo_bridge', output='screen',
             parameters=[{'config_file': os.path.join(share, 'config', 'gz_bridge.yaml'), **sim}]),
        Node(package='nidar_sim', executable='px4_to_ros', output='screen', respawn=True, respawn_delay=1.0, parameters=[sim]),
        *(Node(package='tf2_ros', executable='static_transform_publisher', name=f'tf_{child}', output='log', parameters=[sim],
               arguments=[a for k, v in zip(('x', 'y', 'z', 'roll', 'pitch', 'yaw'), (*xyz, *rpy)) for a in (f'--{k}', str(v))]
               + ['--frame-id', parent, '--child-frame-id', child]) for parent, child, xyz, rpy in frames),
        Node(package='rviz2', executable='rviz2', output='log', parameters=[sim],
             arguments=['-d', os.path.join(share, 'rviz', 'sensors.rviz')], condition=IfCondition(LaunchConfiguration('rviz')))])
