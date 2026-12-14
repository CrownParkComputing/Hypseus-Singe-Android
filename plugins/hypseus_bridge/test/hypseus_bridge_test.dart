import 'package:flutter_test/flutter_test.dart';
import 'package:hypseus_bridge/hypseus_bridge.dart';
import 'package:hypseus_bridge/hypseus_bridge_method_channel.dart';
import 'package:hypseus_bridge/hypseus_bridge_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockHypseusBridgePlatform
    with MockPlatformInterfaceMixin
    implements HypseusBridgePlatform {
  List<String>? launchedArgs;
  String? launchedHomeDir;
  var running = false;
  var quitCalled = false;

  @override
  Future<bool> launch(List<String> args, String homeDir) async {
    launchedArgs = args;
    launchedHomeDir = homeDir;
    running = true;
    return true;
  }

  @override
  Future<void> quit() async {
    quitCalled = true;
    running = false;
  }

  @override
  Future<bool> isRunning() async => running;

  @override
  void setExitHandler(void Function(int code) handler) {}
}

void main() {
  test('MethodChannelHypseusBridge is the default instance', () {
    expect(HypseusBridgePlatform.instance, isInstanceOf<MethodChannelHypseusBridge>());
  });

  test('static facade delegates launch state and quit', () async {
    final fakePlatform = MockHypseusBridgePlatform();
    HypseusBridgePlatform.instance = fakePlatform;

    expect(await HypseusBridge.launch(const ['singe', 'vldp'], '/tmp/home'), isTrue);
    expect(fakePlatform.launchedArgs, const ['singe', 'vldp']);
    expect(fakePlatform.launchedHomeDir, '/tmp/home');
    expect(await HypseusBridge.isRunning(), isTrue);

    await HypseusBridge.quit();
    expect(fakePlatform.quitCalled, isTrue);
    expect(await HypseusBridge.isRunning(), isFalse);
  });
}
