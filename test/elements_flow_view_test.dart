import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sakura_blizzard/sakura_blizzard.dart';
import 'package:simple_3d/simple_3d.dart';

/// 144Hz相当の1フレーム
const Duration _frame144 = Duration(microseconds: 6944);

Sp3dObj _createObj(double y) {
  final Sp3dObj obj = UtilSakuraCreator.sakuraPetal(10, 15, 2);
  obj.physics = BasicDropPhysics(fps: 60);
  obj.move(Sp3dV3D(50, y, 0));
  return obj;
}

Future<List<double>> _recordCenterY(
  WidgetTester tester,
  Sp3dObj obj,
  Size viewSize,
  int frames,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: ElementsFlowView(
        viewSize: viewSize,
        frontLayerElements: [obj],
        backLayerElements: const [],
        fps: 60,
        resetRandomX: false,
        child: const SizedBox(),
      ),
    ),
  );
  final List<double> ys = [];
  for (int i = 0; i < frames; i++) {
    await tester.pump(_frame144);
    ys.add(obj.getCenter().y);
  }
  return ys;
}

void main() {
  testWidgets('Movement is smooth when display rate differs from fps', (
    tester,
  ) async {
    final Sp3dObj obj = _createObj(500);
    final List<double> ys = await _recordCenterY(
      tester,
      obj,
      const Size(100, 1000),
      288,
    );
    // 60fps基準で1ステップ1の速度なので、144Hzでは1フレームあたり60/144進む。
    final List<double> deltas = [
      for (int i = 145; i < ys.length; i++) ys[i - 1] - ys[i],
    ];
    for (final double d in deltas) {
      expect(d, closeTo(60 / 144, 0.01));
    }
    // 1秒あたりの移動量が60であること。
    expect(ys[143] - ys[287], closeTo(60, 0.1));
  });

  testWidgets('Position reset is not interpolated', (tester) async {
    const Size viewSize = Size(100, 100);
    final Sp3dObj obj = _createObj(0);
    final List<double> ys = await _recordCenterY(tester, obj, viewSize, 144);
    final List<double> jumps = [
      for (int i = 1; i < ys.length; i++) ys[i] - ys[i - 1],
    ].where((d) => d > 1).toList();
    // ワープは1フレームで完了し、途中の位置が描画されないこと。
    expect(jumps.length, 1);
    expect(jumps.first, greaterThan(viewSize.height));
  });
}
