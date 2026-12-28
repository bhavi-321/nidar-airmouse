"""For start_config.sh --light: the same drone with smaller and slower camera pictures."""
import sys
import xml.etree.ElementTree as ET

GZ = 'http://gazebosim.org/schema'          # the model uses gz:type without declaring the prefix
ET.register_namespace('gz', GZ)
with open(sys.argv[1]) as f:
    tree = ET.ElementTree(ET.fromstring(f.read().replace('<sdf ', f'<sdf xmlns:gz="{GZ}" ', 1)))
for name, width, height in (('oakd_rgb', 640, 360), ('oakd_depth', 320, 240)):
    sensor = tree.find(f".//sensor[@name='{name}']")
    sensor.find('update_rate').text = '5'
    sensor.find('.//image/width').text, sensor.find('.//image/height').text = str(width), str(height)
tree.write(sys.argv[2])
