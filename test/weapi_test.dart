import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/weapi.dart';
import 'package:pointycastle/export.dart';

void main() {
  // Reference vector produced on the JVM (tool/WeapiRef.java) with a fixed
  // secret, so both implementations are compared byte for byte.
  const secret = '0123456789abcdef';
  const json = '{"limit":50,"offset":0,"total":true}';
  const expectedParams =
      '+/Rq9mxx2zO2Y5U84+xIlRKL6/q9Xzlo6bOCxDA6HosRLhGqilMaWmcsejKwvHfHTZA+FwpKQN0g4XNUmc3FbVsnyWItQAt911qLAwamYFQ=';
  const expectedKey =
      'ac744caab466f1fd5a75228365d15df7add288e8982a2c8f80da5f8f22d54834b5e1eab04dde9dac7341851a98de37463d8ba01d9e9c4d2c546c0f948e3163c667785a1b9c4f160305b0fb1ec3b698de0c704719b2fbc469582654b9c2595317dc40c3ecee32baa6d9753970b66667c01bde9ad34048fa8b2b0f628e56a5bf49';

  test('matches the Kotlin-side weapi vector', () {
    final (params, key) = Weapi.encrypt(json, secret: secret);
    expect(params, expectedParams);
    expect(key, expectedKey);
    expect(key.length, 256);
  });

  test('the params field really decrypts back to the payload', () {
    final (params, _) = Weapi.encrypt(json, secret: secret);
    final first = _aesDecrypt(params, secret);
    final second = _aesDecrypt(first, '0CoJUm6Qyw8W8jud');
    expect(second, json);
    expect(jsonDecode(second), <String, dynamic>{
      'limit': 50,
      'offset': 0,
      'total': true,
    });
  });
}

String _aesDecrypt(String base64Text, String key) {
  final cipher = PaddedBlockCipherImpl(
    PKCS7Padding(),
    CBCBlockCipher(AESEngine()),
  );
  final iv = Uint8List.fromList(utf8.encode('0102030405060708'));
  cipher.init(
    false,
    PaddedBlockCipherParameters<
      ParametersWithIV<KeyParameter>,
      CipherParameters?
    >(
      ParametersWithIV<KeyParameter>(
        KeyParameter(Uint8List.fromList(utf8.encode(key))),
        iv,
      ),
      null,
    ),
  );
  final plain = cipher.process(Uint8List.fromList(base64.decode(base64Text)));
  return utf8.decode(plain);
}
