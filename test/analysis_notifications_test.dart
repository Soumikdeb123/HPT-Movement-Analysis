import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hpt_player_analysis/features/analysis/models/analysis_request.dart';
import 'package:hpt_player_analysis/features/analysis/models/analysis_result.dart';
import 'package:hpt_player_analysis/features/analysis/repositories/analysis_gateway.dart';
import 'package:hpt_player_analysis/features/analysis/repositories/http_analysis_gateway.dart';
import 'package:hpt_player_analysis/features/analysis/services/analysis_video_picker.dart';
import 'package:hpt_player_analysis/features/analysis/view_models/analysis_view_model.dart';
import 'package:hpt_player_analysis/features/players/models/player_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hpt/analysis_notifications');
  final calls = <MethodCall>[];
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async { calls.add(call); });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  Future<AnalysisViewModel> prepare(_Gateway gateway) async {
    final vm = AnalysisViewModel(gateway, _Picker());
    vm.selectPlayer(const PlayerProfile(id: 'test-player', name: 'Test player'));
    await vm.selectVideo();
    addTearDown(vm.dispose);
    return vm;
  }
  List<String> titles() => calls.where((c) => c.method == 'show')
      .map((c) => (c.arguments as Map)['title'] as String).toList();

  test('posts checking, processing once, then completion', () async {
    final gateway = _Gateway();
    final vm = await prepare(gateway);
    final work = vm.startAnalysis();
    gateway.progress!(0.2);
    gateway.progress!(0.5);
    gateway.result.complete(_result);
    await work;
    await Future<void>.delayed(Duration.zero);
    expect(titles(), ['Checking video', 'Analyzing...', 'Analysis complete.']);
    expect((calls.first.arguments as Map)['start'], true);
    expect((calls.last.arguments as Map)['ongoing'], false);
  });
  test('failure replaces progress with failure notification', () async {
    final gateway = _Gateway();
    final vm = await prepare(gateway);
    final work = vm.startAnalysis();
    gateway.result.completeError(const AnalysisGatewayException('Test failure'));
    await work;
    await Future<void>.delayed(Duration.zero);
    expect(titles(), ['Checking video', 'Analysis failed.']);
    expect(vm.status, AnalysisStatus.failed);
  });
  test('cancellation clears progress and suppresses late completion', () async {
    final gateway = _Gateway();
    final vm = await prepare(gateway);
    final work = vm.startAnalysis();
    gateway.progress!(0.2);
    await vm.cancelAnalysis();
    gateway.result.complete(_result);
    await work;
    await Future<void>.delayed(Duration.zero);
    expect(calls.last.method, 'clearProgress');
    expect(titles(), isNot(contains('Analysis complete.')));
    expect(vm.status, AnalysisStatus.idle);
  });
  test('reset ignores late callbacks and clears progress', () async {
    final gateway = _Gateway();
    final vm = await prepare(gateway);
    final work = vm.startAnalysis();
    vm.reset();
    gateway.progress!(0.9);
    gateway.result.complete(_result);
    await work;
    await Future<void>.delayed(Duration.zero);
    expect(titles(), ['Checking video']);
    expect(calls.last.method, 'clearProgress');
  });
  test('platform notification failure does not fail the analysis', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async { throw PlatformException(code: 'denied'); });
    final gateway = _Gateway();
    final vm = await prepare(gateway);
    final work = vm.startAnalysis();
    gateway.result.complete(_result);
    await work;
    await Future<void>.delayed(Duration.zero);
    expect(vm.status, AnalysisStatus.completed);
  });
}

class _Picker implements AnalysisVideoPicker {
  @override
  Future<SelectedVideo?> pickVideo() async =>
      const SelectedVideo(path: 'test.mp4', name: 'test.mp4', sizeBytes: 1);
}
class _Gateway implements AnalysisGateway {
  final result = Completer<AnalysisResult>();
  ProgressCallback? progress;
  @override
  Future<AnalysisResult> analyseVideo(AnalysisRequest request, {
    required ProgressCallback onProgress,
    required AnalysisCancellationToken cancellationToken,
    VideoValidatedCallback? onVideoValidated,
  }) { progress = onProgress; return result.future; }
  @override
  Future<void> cancelAnalysis(AnalysisCancellationToken token) async {
    token.requestCancellation();
  }
  @override
  Future<void> deleteAnalysis(String id) async {}
}
final _result = AnalysisResult.fromJson(const {'players': [], 'warnings': []},
    analysisId: 'notification-test');
