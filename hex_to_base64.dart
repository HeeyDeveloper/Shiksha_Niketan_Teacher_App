import 'dart:convert';
import 'dart:typed_data';

void main() {
  String hex = "A1714E24759CC49D45943CC158A9BE586D4D97BD";
  List<int> bytes = [];
  for (int i = 0; i < hex.length; i += 2) {
    bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
  }
  print(base64.encode(Uint8List.fromList(bytes)));
}
