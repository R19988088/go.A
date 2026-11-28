import 'package:mygo_flutter/data/weapi.dart';

void main() {
  final (params, key) = Weapi.encrypt(
    '{"limit":50,"offset":0,"total":true}',
    secret: '0123456789abcdef',
  );
  print(params);
  print(key);
}
