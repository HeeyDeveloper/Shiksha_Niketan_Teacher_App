import base64
import binascii

hex_str = "A1714E24759CC49D45943CC158A9BE586D4D97BD"
binary_data = binascii.unhexlify(hex_str)
base64_str = base64.b64encode(binary_data).decode('utf-8')
print(base64_str)
