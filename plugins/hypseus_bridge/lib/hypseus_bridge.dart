import 'hypseus_bridge_platform_interface.dart';

class HypseusBridge {
  static void setExitHandler(void Function(int code) handler) {
    HypseusBridgePlatform.instance.setExitHandler(handler);
  }

  static Future<bool> launch(List<String> args, String homeDir, {String controls = 'sword'}) =>
      HypseusBridgePlatform.instance.launch(args, homeDir, controls: controls);

  static Future<void> quit() => HypseusBridgePlatform.instance.quit();

  static Future<bool> isRunning() => HypseusBridgePlatform.instance.isRunning();
}
