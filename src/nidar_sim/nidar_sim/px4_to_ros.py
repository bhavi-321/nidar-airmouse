"""PX4's measurements as normal ROS messages. Read only: it never commands the drone.

    /mtf01/range   sensor_msgs/Range       the MTF-01's rangefinder
    /nidar/odom    nav_msgs/Odometry       PX4's position, and TF odom -> base_link
"""
import math

import numpy as np
import rclpy
from geometry_msgs.msg import TransformStamped
from nav_msgs.msg import Odometry
from px4_msgs.msg import DistanceSensor, VehicleOdometry
from rclpy.executors import ExternalShutdownException
from rclpy.node import Node
from rclpy.qos import QoSProfile, ReliabilityPolicy
from rclpy.time import Time
from sensor_msgs.msg import Range
from tf2_ros import TransformBroadcaster

from nidar_sim import frames
from nidar_sim.px4_clock import Px4Clock


def topic(name, msg):
    """PX4 adds the message version to the name: /fmu/out/vehicle_status_v1."""
    version = getattr(msg, 'MESSAGE_VERSION', 0)
    return f'/fmu/out/{name}' + (f'_v{version}' if version else '')


class Px4ToRos(Node):
    def __init__(self):
        super().__init__('px4_to_ros')
        self.px4_clock = Px4Clock(lambda: self.get_clock().now().nanoseconds * 1e-9,
                                  self.get_parameter('use_sim_time').value)
        fast = QoSProfile(depth=5, reliability=ReliabilityPolicy.BEST_EFFORT)

        for name, msg, callback in (('distance_sensor', DistanceSensor, self._range), ('vehicle_odometry', VehicleOdometry, self._odom)):
            self.create_subscription(msg, topic(name, msg), callback, fast)
        self.pub_range = self.create_publisher(Range, '/mtf01/range', 10)
        self.pub_odom = self.create_publisher(Odometry, '/nidar/odom', 10)
        self.tf = TransformBroadcaster(self)

    def stamp(self, px4_us, stream):
        t = self.px4_clock.stamp(px4_us, stream)
        return None if t is None else Time(nanoseconds=int(t * 1e9)).to_msg()

    def _range(self, m):
        stamp = self.stamp(m.timestamp, 'range')
        if m.orientation != DistanceSensor.ROTATION_DOWNWARD_FACING or stamp is None:
            return
        valid = m.signal_quality != 0 and m.min_distance <= m.current_distance <= m.max_distance
        r = Range(radiation_type=Range.INFRARED, field_of_view=0.1)
        r.header.stamp, r.header.frame_id = stamp, 'lidar_sensor_link'
        r.min_range, r.max_range = m.min_distance, m.max_distance
        r.range = float(m.current_distance) if valid else math.inf
        self.pub_range.publish(r)

    def _odom(self, m):
        p, q, v = (np.array(a, float) for a in (m.position, m.q, m.velocity))
        stamp = self.stamp(m.timestamp_sample, 'odom')
        if stamp is None or m.pose_frame != m.POSE_FRAME_NED or not np.isfinite(np.concatenate((p, q, v))).all():
            return
        R = frames.attitude_px4_to_ros(q)                   # base_link -> odom
        if m.velocity_frame == m.VELOCITY_FRAME_NED:
            v = R.T @ frames.enu_ned(v)                     # Odometry wants it in base_link
        elif m.velocity_frame == m.VELOCITY_FRAME_BODY_FRD:
            v = frames.flu_frd(v)
        else:
            return
        o = Odometry()
        o.header.stamp, o.header.frame_id, o.child_frame_id = stamp, 'odom', 'base_link'
        t = TransformStamped(header=o.header, child_frame_id='base_link')
        x, y, z = map(float, frames.enu_ned(p))
        c, d = o.pose.pose.position, t.transform.translation
        c.x, c.y, c.z = d.x, d.y, d.z = x, y, z
        r = o.pose.pose.orientation
        r.w, r.x, r.y, r.z = map(float, frames.matrix_to_quat(R))
        t.transform.rotation = r
        o.twist.twist.linear.x, o.twist.twist.linear.y, o.twist.twist.linear.z = map(float, v)
        w = o.twist.twist.angular
        w.x, w.y, w.z = map(float, frames.flu_frd(np.nan_to_num(np.array(m.angular_velocity, float))))
        pv, ov, vv = (np.nan_to_num(np.array(a, float)) for a in
                      (m.position_variance, m.orientation_variance, m.velocity_variance))
        o.pose.covariance[::7] = [float(a) for a in (*frames.NED_ENU.__abs__() @ pv, *ov)]
        o.twist.covariance[::7] = [float(a) for a in (*vv, 0, 0, 0)]
        self.pub_odom.publish(o)
        self.tf.sendTransform(t)


def main():
    rclpy.init()
    try:
        rclpy.spin(Px4ToRos())
    except (KeyboardInterrupt, ExternalShutdownException):
        pass
    finally:
        rclpy.try_shutdown()
