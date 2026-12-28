"""For start_config.sh: exit code 0 as soon as PX4 sends its position steadily."""
import sys
import time

import rclpy
from px4_msgs.msg import VehicleLocalPosition
from rclpy.qos import qos_profile_sensor_data

rclpy.init()
node, got = rclpy.create_node('wait_for_px4'), []
node.create_subscription(VehicleLocalPosition, f'/fmu/out/vehicle_local_position_v{VehicleLocalPosition.MESSAGE_VERSION}',
                         got.append, qos_profile_sensor_data)
end = time.monotonic() + float(sys.argv[1])
while time.monotonic() < end and len(got) < 50:
    rclpy.spin_once(node, timeout_sec=0.2)
sys.exit(0 if len(got) >= 50 else 1)
