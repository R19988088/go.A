/// The weapi envelope: two AES passes plus a reversed-key RSA, byte-for-byte
/// the same construction as the Kotlin implementation (`Weapi.kt`). Only the
/// endpoints with no plain variant (album and podcast subscriptions) need it.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class Weapi {
  static const String _iv = '0102030405060708';
  static const String _key = '0CoJUm6Qyw8W8jud';
  static const String _exp = '010001';
  static const String _mod =
      '00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec'
      '4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813'
      'cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';
  static const String _alphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  static final Random _random = Random.secure();

  /// Returns the two form fields weapi expects.
  ///
  /// [secret] exists for the byte-for-byte unit test: the Kotlin build draws a
  /// fresh 16 character secret each call, and the reference vectors were
  /// produced with a fixed one on the JVM.
  static (String, String) encrypt(String json, {String? secret}) {
    final pass = secret ?? _randomSecret();
    final params = _aes(_aes(json, _key), pass);
    final keyHex = (utf8.encode(
      pass,
    )..toList()).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final enc = BigInt.parse(keyHex, radix: 16)
        .modPow(BigInt.parse(_exp, radix: 16), BigInt.parse(_mod, radix: 16))
        .toRadixString(16)
        .padLeft(256, '0');
    return (params, enc);
  }

  static String _randomSecret() {
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(_alphabet[_random.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// AES/CBC/PKCS5Padding, which is PKCS7 at a 128-bit block size.
  static String _aes(String text, String key) {
    final cipher = PaddedBlockCipherImpl(
      PKCS7Padding(),
      CBCBlockCipher(AESEngine()),
    );
    final iv = Uint8List.fromList(utf8.encode(_iv));
    cipher.init(
      true,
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
    final encrypted = cipher.process(Uint8List.fromList(utf8.encode(text)));
    return base64.encode(encrypted);
  }
}
