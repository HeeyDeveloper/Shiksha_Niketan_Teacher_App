import 'dart:convert';
import 'package:crypto/crypto.dart';

void main() {
  String packageName = "com.shikshaniketan.app";
  // The signature hash required is the full hex of the certificate, 
  // but often for debug keys, we can try with the SHA-1 or the standard cert.
  // Actually, the standard method uses the hex of the app's signature.
  // I will use the SHA-1 we have as a test, but usually it's the full cert hex.
  String hexSignature = "A1714E24759CC49D45943CC158A9BE586D4D97BD";
  
  String input = "$packageName $hexSignature";
  var bytes = utf8.encode(input);
  var digest = sha256.convert(bytes);
  
  // The first 9 bytes
  var first9 = digest.bytes.sublist(0, 9);
  String base64Hash = base64.encode(first9);
  
  print("Input: $input");
  print("11-char Hash: ${base64Hash.substring(0, 11)}");
}
