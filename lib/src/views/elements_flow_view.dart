import 'dart:math';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:simple_3d/simple_3d.dart';
import 'package:simple_3d_renderer/simple_3d_renderer.dart';

///
/// (en) A general-purpose view for creating 3D effects.
/// This widget is intended to be used as a child widget.
///
/// (ja) 3Dエフェクト作成用の汎用のビューです。
/// このウィジェットは子ウィジェットとして使用されることを想定しています。
///
class ElementsFlowView extends StatefulWidget {
  final Widget child;
  final Size viewSize;
  final List<Sp3dObj> frontLayerElements;
  final List<Sp3dObj> backLayerElements;
  final int fps;
  final double minBrightness;
  final bool resetRandomX;
  final bool showIndicatorOnLoading;
  final bool enablePositionReset;

  /// * [child] : A child view will placed between the front and back layers.
  /// * [viewSize] : This view size.
  /// * [frontLayerElements] : A list of objects to place on the front layer.
  /// * [backLayerElements] : A list of objects to place on the back layer.
  /// * [fps] : The screen fps.
  /// * [minBrightness] : The maximum magnification of how dark the object
  /// will be when rotated. 0 is the darkest,
  /// and 1 means the brightness will not change.
  /// * [resetRandomX] : Specifies whether to change the x coordinate
  /// when the object falls to the bottom and then falls again from the top.
  /// * [showIndicatorOnLoading] : If true, an indicator will be displayed
  /// while loading. If false, the child will be displayed.
  /// * [enablePositionReset] : Specifies whether the object's position is
  /// reset after it falls. Set to false for one-time effects.
  const ElementsFlowView({
    required this.child,
    required this.viewSize,
    required this.frontLayerElements,
    required this.backLayerElements,
    this.fps = 60,
    this.minBrightness = 0.80,
    this.resetRandomX = true,
    this.showIndicatorOnLoading = true,
    this.enablePositionReset = true,
    super.key,
  });

  @override
  State<ElementsFlowView> createState() => _ElementsFlowViewState();

  /// (en) Method to update the object's position.
  /// This method is called once per 1/fps second of elapsed time,
  /// synchronized with the screen refresh.
  ///
  /// (ja) 画面更新に同期し、経過時間1/fps秒ごとに1回呼ばれる、
  /// オブジェクトの位置を更新するメソッドです。
  ///
  /// * [obj] : The target object of position update.
  ///
  /// Returns true if the object's position was reset (moved back to the top).
  bool updateObjPosition(Sp3dObj obj) {
    bool isReset = false;
    final Sp3dPhysics? physics = obj.physics;
    if (physics == null) return isReset;
    // velocity は内部状態を進めるため、1ステップにつき1回だけ取得する。
    final Sp3dV3D? velocity = physics.velocity;
    if (velocity != null) {
      obj.move(velocity);
      // reset position
      if (obj.getCenter().y < -1 * (viewSize.height / 8)) {
        if (enablePositionReset) {
          isReset = true;
          if (resetRandomX) {
            final Sp3dV3D diff = Sp3dV3D(0, 0, 0) - obj.getCenter();
            obj.move(diff);
            obj.move(
              Sp3dV3D(
                viewSize.width * Random().nextDouble(),
                viewSize.height * 1.125,
                0,
              ),
            );
          } else {
            obj.move(Sp3dV3D(0, viewSize.height * 1.125, 0));
          }
        }
      }
      // object rotation
      final Sp3dV3D? rotateAxis = physics.rotateAxis;
      final double? angularVelocity = physics.angularVelocity;
      if (rotateAxis != null && angularVelocity != null) {
        obj.rotateInPlace(rotateAxis, angularVelocity);
      }
    }
    return isReset;
  }
}

/// 描画補間のため、1オブジェクト分の直前と最新の物理ステップ後の頂点座標を保持するクラス。
class _InterpolationSnapshot {
  final Sp3dObj obj;

  /// 直前の物理ステップ後の頂点座標（x, y, zの順）
  Float64List prev;

  /// 最新の物理ステップ後の頂点座標（x, y, zの順）
  Float64List curr;

  _InterpolationSnapshot(this.obj)
    : prev = Float64List(0),
      curr = Float64List(0) {
    reset();
  }

  /// 補間を打ち切り、prev と curr の両方をオブジェクトの現在の座標に合わせる。
  void reset() {
    final int len = obj.vertices.length * 3;
    if (curr.length != len) {
      prev = Float64List(len);
      curr = Float64List(len);
    }
    capture(curr);
    prev.setAll(0, curr);
  }

  /// 頂点数が外部から変更されているかどうか。
  bool get isSizeChanged => curr.length != obj.vertices.length * 3;

  /// オブジェクトの現在の頂点座標を buf に保存する。
  void capture(Float64List buf) {
    final List<Sp3dV3D> v = obj.vertices;
    for (int i = 0; i < v.length; i++) {
      buf[i * 3] = v[i].x;
      buf[i * 3 + 1] = v[i].y;
      buf[i * 3 + 2] = v[i].z;
    }
  }

  /// 最新の物理状態をオブジェクトに戻す。
  void restore() => interpolate(1);

  /// prev と curr を t (0〜1) で線形補間した座標をオブジェクトに書き込む。
  void interpolate(double t) {
    if (isSizeChanged) return;
    final List<Sp3dV3D> v = obj.vertices;
    for (int i = 0; i < v.length; i++) {
      final int j = i * 3;
      v[i].x = prev[j] + (curr[j] - prev[j]) * t;
      v[i].y = prev[j + 1] + (curr[j + 1] - prev[j + 1]) * t;
      v[i].z = prev[j + 2] + (curr[j + 2] - prev[j + 2]) * t;
    }
  }
}

class _ElementsFlowViewState extends State<ElementsFlowView>
    with SingleTickerProviderStateMixin {
  late final Sp3dCamera _camera;
  Sp3dWorld? _backWorld;
  Sp3dWorld? _frontWorld;
  bool _worldLoaded = false;
  final ValueNotifier<int> _vn = ValueNotifier(0);
  late final Sp3dLight _light;

  /// 画面更新に同期して物理演算を進めるためのTicker
  late final Ticker _ticker;

  /// 前回のTicker呼び出し時点の経過時間
  Duration _lastElapsed = Duration.zero;

  /// まだ物理演算に消化されていない経過時間（マイクロ秒）
  double _accumulatedMicros = 0;

  /// 1回の画面更新で消化する経過時間の上限（マイクロ秒）。
  /// 処理落ちや復帰直後に大量のステップを一度に処理して飛ぶのを防ぐ。
  static const int _maxFrameMicros = 100000;

  /// 描画補間用のスナップショット（前面、背面の順）
  late final List<_InterpolationSnapshot> _snapshots;

  @override
  void initState() {
    super.initState();
    _light = Sp3dLight(Sp3dV3D(0, 0, -1), minBrightness: widget.minBrightness);
    _camera = Sp3dOrthographicCamera(
      Sp3dV3D(widget.viewSize.width / 2, widget.viewSize.height / 2, 3000),
      6000,
    );
    _snapshots = [
      for (Sp3dObj i in widget.frontLayerElements) _InterpolationSnapshot(i),
      for (Sp3dObj i in widget.backLayerElements) _InterpolationSnapshot(i),
    ];
    _ticker = createTicker(_onTick)..start();
    _loadImage();
  }

  /// 経過時間を蓄積し、1/fps秒分たまるごとに物理演算を1ステップ進める。
  /// 描画は毎フレーム行い、直前と最新の物理ステップの間を
  /// 端数時間の割合で線形補間して滑らかに表示する。
  void _onTick(Duration elapsed) {
    final int deltaMicros = (elapsed - _lastElapsed).inMicroseconds;
    _lastElapsed = elapsed;
    _accumulatedMicros += min(deltaMicros, _maxFrameMicros);
    final double stepMicros = Duration.microsecondsPerSecond / widget.fps;
    final int steps = _accumulatedMicros ~/ stepMicros;
    if (steps > 0) {
      _accumulatedMicros -= steps * stepMicros;
      for (_InterpolationSnapshot s in _snapshots) {
        if (s.isSizeChanged) {
          s.reset();
        } else {
          s.restore();
        }
      }
      for (int n = 0; n < steps; n++) {
        final bool isLastStep = n == steps - 1;
        for (_InterpolationSnapshot s in _snapshots) {
          if (isLastStep) s.capture(s.prev);
          final bool isReset = widget.updateObjPosition(s.obj);
          if (isLastStep) {
            if (isReset) {
              // ワープ移動は補間しない
              s.reset();
            } else {
              s.capture(s.curr);
            }
          }
        }
      }
    }
    final double t = _accumulatedMicros / stepMicros;
    for (_InterpolationSnapshot s in _snapshots) {
      s.interpolate(t);
    }
    _vn.value += 1; // 状態の更新
  }

  @override
  void dispose() {
    _ticker.dispose();
    _vn.dispose();
    super.dispose();
  }

  void _loadImage() {
    _backWorld = Sp3dWorld(widget.backLayerElements);
    _frontWorld = Sp3dWorld(widget.frontLayerElements);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted && _backWorld != null && _frontWorld != null) {
        List<Sp3dObj> backErrObjs = await _backWorld!.initImages();
        List<Sp3dObj> frontErrObjs = await _frontWorld!.initImages();
        if (backErrObjs.isNotEmpty) {
          debugPrint(
            "ElementsFlowView: Caught Sp3dMaterial error in backLayerElements. The image index is invalid or the image cannot be loaded.",
          );
        }
        if (frontErrObjs.isNotEmpty) {
          debugPrint(
            "ElementsFlowView: Caught Sp3dMaterial Error in frontLayerElements. The image index is invalid or the image cannot be loaded.",
          );
        }
        if (mounted) {
          setState(() {
            _worldLoaded = true;
          });
        }
      }
    });
  }

  /// 必要な分だけスタックの内容を返します。
  List<Widget> _getStackChildren() {
    if (widget.backLayerElements.isEmpty &&
        widget.frontLayerElements.isNotEmpty) {
      return [
        widget.child,
        Sp3dRenderer(
          widget.viewSize,
          Sp3dV2D(widget.viewSize.width / 2, widget.viewSize.height / 2),
          _frontWorld!,
          _camera,
          _light,
          allowUserWorldRotation: false,
          allowUserWorldZoom: false,
          checkTouchObj: false,
          useUserGesture: false,
          vn: _vn,
        ),
      ];
    } else if (widget.backLayerElements.isNotEmpty &&
        widget.frontLayerElements.isEmpty) {
      return [
        Sp3dRenderer(
          widget.viewSize,
          Sp3dV2D(widget.viewSize.width / 2, widget.viewSize.height / 2),
          _backWorld!,
          _camera,
          _light,
          allowUserWorldRotation: false,
          allowUserWorldZoom: false,
          checkTouchObj: false,
          useUserGesture: false,
          vn: _vn,
        ),
        widget.child,
      ];
    } else {
      return [
        Sp3dRenderer(
          widget.viewSize,
          Sp3dV2D(widget.viewSize.width / 2, widget.viewSize.height / 2),
          _backWorld!,
          _camera,
          _light,
          allowUserWorldRotation: false,
          allowUserWorldZoom: false,
          checkTouchObj: false,
          useUserGesture: false,
          vn: _vn,
        ),
        widget.child,
        Sp3dRenderer(
          widget.viewSize,
          Sp3dV2D(widget.viewSize.width / 2, widget.viewSize.height / 2),
          _frontWorld!,
          _camera,
          _light,
          allowUserWorldRotation: false,
          allowUserWorldZoom: false,
          checkTouchObj: false,
          useUserGesture: false,
          vn: _vn,
        ),
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_worldLoaded && _backWorld != null && _frontWorld != null) {
      return Stack(children: _getStackChildren());
    } else {
      if (widget.showIndicatorOnLoading) {
        return const Center(child: CircularProgressIndicator());
      } else {
        return Stack(children: [widget.child]);
      }
    }
  }
}
