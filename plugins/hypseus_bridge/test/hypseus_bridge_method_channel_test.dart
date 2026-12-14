import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hypseus_bridge/hypseus_bridge_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final platform = MethodChannelHypseusBridge();
  const channel = MethodChannel('retrobluth/hypseus');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall methodCall) async {
      calls.add(methodCall);
      switch (methodCall.method) {
        case 'launch':
          return true;
        case 'isRunning':
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('launch sends args and homeDir', () async {
    expect(await platform.launch(const ['singe', 'vldp'], '/tmp/home'), isTrue);
    expect(calls.single.method, 'launch');
    expect(calls.single.arguments, <String, Object>{
      'args': const ['singe', 'vldp'],
      'homeDir': '/tmp/home',
    });
  });

  test('isRunning returns boolean', () async {
    expect(await platform.isRunning(), isTrue);
    expect(calls.single.method, 'isRunning');
  });
}
