/// Scan-to-login, the way the desktop client does it: ask for a unikey, draw the
/// code on device, then poll until the phone confirms.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/api.dart';
import '../../data/platform.dart';
import '../../theme/tokens.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.api,
    required this.onLogin,
    required this.onSkip,
    this.note,
  });

  final Api api;
  final void Function(String cookie) onLogin;
  final VoidCallback onSkip;
  final String? note;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  int _attempt = 0;
  String? _key;
  String _status = '正在获取二维码…';
  bool _failed = false;
  bool _alive = true;

  @override
  void initState() {
    super.initState();
    _run(0);
  }

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }

  Future<void> _run(int attempt) async {
    _attempt = attempt;
    if (!mounted) return;
    setState(() {
      _failed = false;
      _status = '正在获取二维码…';
    });
    String? unikey;
    try {
      unikey = await widget.api.qrKey();
    } catch (_) {
      unikey = null;
    }
    if (!mounted || _attempt != attempt) return;
    if (unikey == null || unikey.isEmpty) {
      setState(() {
        _failed = true;
        _status = '取不到二维码，检查网络后重试';
      });
      return;
    }
    setState(() {
      _key = unikey;
      _status = '用网易云音乐 App 扫描上方二维码';
    });
    while (_alive && _attempt == attempt) {
      await Future<void>.delayed(const Duration(milliseconds: 1800));
      if (!mounted || _attempt != attempt) return;
      Qr? res;
      try {
        res = await widget.api.qrPoll(unikey);
      } catch (_) {
        res = null;
      }
      if (!mounted || _attempt != attempt) return;
      if (res == null) {
        setState(() => _status = '轮询失败，稍后重试');
        continue;
      }
      switch (res.code) {
        case 803:
          setState(() => _status = '登录成功，正在同步资料库…');
          final cookie = res.cookie;
          if (cookie != null) widget.onLogin(cookie);
          return;
        case 800:
          setState(() {
            _failed = true;
            _status = '二维码已过期';
          });
          return;
        default:
          setState(() => _status = res!.message);
      }
    }
  }

  void _openUrl() {
    final key = _key;
    if (key == null) return;
    PlatformBridge.openUrl('https://music.163.com/login?codekey=$key');
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: Tok.bg,
      child: Column(
        children: <Widget>[
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                top: top,
                bottom: bottom,
                left: 26,
                right: 26,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onSkip,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Text(
                              '先逛逛',
                              style: tokText(12.5, color: Tok.muted),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 34),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        'MyGo',
                        style: tokText(
                          34,
                          weight: FontWeight.w700,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '云音乐',
                        style: tokText(
                          15,
                          weight: FontWeight.w600,
                          color: Tok.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '扫码登录，同步你的歌单、专辑与收藏',
                    style: tokText(12, color: Tok.faint),
                  ),
                  const SizedBox(height: 34),
                  Center(
                    child: Container(
                      width: 248,
                      height: 248,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFFFF),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      alignment: Alignment.center,
                      child: _key == null
                          ? Text('…', style: tokText(28, color: Tok.faint))
                          : QrImageView(
                              data:
                                  'https://music.163.com/login?codekey=${_key!}',
                              version: QrVersions.auto,
                              size: 216,
                              backgroundColor: const Color(0xFFFFFFFF),
                              padding: EdgeInsets.zero,
                              errorCorrectionLevel: QrErrorCorrectLevel.L,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Color(0xFF141416),
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Color(0xFF141416),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.note ?? _status,
                    textAlign: TextAlign.center,
                    style: tokText(
                      13,
                      color: (_failed || widget.note != null)
                          ? Tok.red
                          : Tok.muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _run(_attempt + 1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Tok.chip,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text('刷新二维码', style: tokText(12)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _openUrl,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        '同一部手机可以点这里，在浏览器里确认登录',
                        textAlign: TextAlign.center,
                        style: tokText(11.5, color: Tok.red),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '打开网易云音乐 App → 右上角「扫一扫」',
                    textAlign: TextAlign.center,
                    style: tokText(11.5, color: Tok.faint),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '登录即表示同意《用户协议》与《隐私政策》',
                      textAlign: TextAlign.center,
                      style: tokText(10.5, color: Tok.faint),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
