import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'hypseus_bridge_platform_interface.dart';

class MethodChannelHypseusBridge extends HypseusBridgePlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('retrobluth/hypseus');

  @override
  Future<bool> launch(List<String> args, String homeDir, {String controls = 'sword'}) async {
    final value = await methodChannel.invokeMethod<bool>('launch', <String, Object>{
      'args': args,
      'homeDir': homeDir,
      'controls': controls,
    });
    return value ?? false;
  }

  @override
  Future<void> quit() => methodChannel.invokeMethod<void>('quit');

  @override
  Future<bool> isRunning() async =>
      (await methodChannel.invokeMethod<bool>('isRunning')) ?? false;

  @override
  void setExitHandler(void Function(int code) handler) {
    methodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onExit') {
        final args = (call.arguments as Map?) ?? const {};
        handler((args['code'] as num?)?.toInt() ?? -1);
      }
    });
  }
}
