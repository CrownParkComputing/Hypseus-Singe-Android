import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'hypseus_bridge_method_channel.dart';

abstract class HypseusBridgePlatform extends PlatformInterface {
  HypseusBridgePlatform() : super(token: _token);

  static final Object _token = Object();

  static HypseusBridgePlatform _instance = MethodChannelHypseusBridge();

  static HypseusBridgePlatform get instance => _instance;

  static set instance(HypseusBridgePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<bool> launch(List<String> args, String homeDir, {String controls = 'sword'}) {
    throw UnimplementedError('launch() has not been implemented.');
  }

  Future<void> quit() {
    throw UnimplementedError('quit() has not been implemented.');
  }

  Future<bool> isRunning() {
    throw UnimplementedError('isRunning() has not been implemented.');
  }

  void setExitHandler(void Function(int code) handler) {
    throw UnimplementedError('setExitHandler() has not been implemented.');
  }
}
