from glob import glob

from setuptools import find_packages, setup

setup(
    name='nidar_sim', version='1.0.0', packages=find_packages(exclude=['test']),
    data_files=[('share/ament_index/resource_index/packages', ['resource/nidar_sim']), ('share/nidar_sim', ['package.xml']),
                *((f'share/nidar_sim/{d}', glob(f'{d}/*')) for d in ('launch', 'config', 'rviz'))],
    install_requires=['setuptools'], zip_safe=True, maintainer='NIDAR AirMouse team', maintainer_email='noreply@example.com',
    description="The simulated drone's sensors and position in ROS 2", license='MIT',
    entry_points={'console_scripts': ['px4_to_ros = nidar_sim.px4_to_ros:main']})
