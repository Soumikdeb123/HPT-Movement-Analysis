import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hpt_player_analysis/features/analysis/models/analysis_result.dart';
import 'package:hpt_player_analysis/features/analysis/views/force_velocity_chart.dart';

void main() {
  for (final width in [320.0, 360.0, 412.0]) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('baseline chart fits width $width at text scale $scale', (tester) async {
        tester.view.physicalSize = Size(width, 2000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final analysis = ForceVelocityAnalysis.fromJson({
          'status': 'available',
          'currentCurve': [
            {'velocityMps': 0.3, 'forceNPerKg': 2.0},
            {'velocityMps': 1.2, 'forceNPerKg': 1.4},
          ],
          'baselineCurve': [
            {'velocityMps': 0.3, 'forceNPerKg': 1.3},
            {'velocityMps': 1.2, 'forceNPerKg': 1.0},
          ],
          'comparisonStatus': 'above',
          'comparisonSummary': 'Above usual overall',
          'comparisonDetail': 'Largest difference at 0.3–0.4 m/s: 42.0% above personal baseline.',
        });
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ForceVelocityChart(analysis: analysis),
          )),
        ));
        expect(tester.takeException(), isNull);
        expect(find.text('This match'), findsOneWidget);
        expect(find.text('Personal baseline'), findsOneWidget);
        for (final label in ['This match', 'Personal baseline', 'Match performance']) {
          final rect = tester.getRect(find.text(label));
          expect(rect.left, greaterThanOrEqualTo(24));
          expect(rect.right, lessThanOrEqualTo(width - 24));
        }
      });
    }
  }
}
