import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:simple_3d/simple_3d.dart';
import 'package:util_simple_3d/util_simple_3d.dart';

import 'package:sakura_blizzard/src/physics/util_damped_step.dart';

///
/// (en) A class for physics calculations that simulates confetti
///      bursting in a specified direction, then smoothly transitioning
///      to a gentle hirahira (flutter) falling motion via linear
///      interpolation.
///
/// (ja) 指定した方向に飛び散った後、線形補間によってなめらかに
///      ひらひら落下へ移行する物理演算クラスです。
///
/// Author Masahide Mori
///
class DirectionalConfettiHirahiraPhysics extends Sp3dPhysics {
  /// 爆発フェーズの速度（内部状態）
  double _vx;
  double _vy;

  /// 爆発フェーズ
  final double gravity;
  final double damping;

  /// フェーズ管理
  /// 0: 爆発, 1: 遷移, 2: 落下
  int _phase = 0;

  /// 爆発フェーズの長さ（1/120秒単位）
  final int maxBurstFrames;
  double _burstFrames = 0;

  /// 遷移フェーズの長さ（1/120秒単位）と進捗
  final int transitionFrames;
  double _transitionFrames = 0;

  /// 落下フェーズ（HirahiraDrop相当）
  double _nowPoint = 0;
  final double baseFallSpeed;
  late final double _fallSpeed;
  final int _lrMovement = Random().nextBool() ? 1 : -1;
  final double minShiftValue;
  final double maxShiftValue;
  late final double _shiftValue;
  final Size size;
  late final double _targetLength;

  /// 回転関連パラメータ
  late final double rotationSpeed;
  late final double rotationDirection;

  /// fpsによらず速度を一定にするためのパラメータ
  final int fps;

  /// * [size] : The widget size. Used for hirahira fall calculation.
  /// * [direction] : The direction and strength of the explosion.
  ///   The vector's magnitude is used as the base burst speed.
  ///   e.g. Sp3dV3D(0, 5, 0) bursts upward with speed 5.
  /// * [spreadAngle] : The spread angle in radians around [direction].
  ///   0 means all objects fly in exactly the same direction.
  ///   pi means half-sphere spread.
  ///   2*pi means full random direction.
  /// * [speedVariance] : Random variance added to the base burst speed.
  /// * [gravity] : Gravitational acceleration per 1/120 second
  ///   during burst phase.
  /// * [damping] : Air resistance damping factor per 1/120 second
  ///   during burst phase (0–1).
  /// * [maxBurstFrames] : Length of the burst phase, in units of 1/120 second.
  ///   Defaults to 120 (1 second).
  /// * [transitionFrames] : Length of the smooth interpolation
  ///   between burst and hirahira phases, in units of 1/120 second.
  ///   Defaults to 60 (0.5 seconds).
  /// * [baseFallSpeed] : Base falling speed in hirahira phase.
  /// * [minShiftValue] : Min lateral swing range in hirahira phase.
  /// * [maxShiftValue] : Max lateral swing range in hirahira phase.
  /// * [rotationSpeed] : The object rotation speed.
  ///   If not specified, a random value will be set.
  /// * [rotationDirection] : Specifies whether to rotate
  ///   the object counterclockwise or clockwise, as 1 or -1.
  ///   If not specified, a random value will be set.
  /// * [fps] : The screen fps.
  DirectionalConfettiHirahiraPhysics(
    this.size, {
    required Sp3dV3D direction,
    double spreadAngle = pi / 4,
    double speedVariance = 2.0,
    this.gravity = 0.15,
    this.damping = 0.98,
    this.maxBurstFrames = 120,
    this.transitionFrames = 60,
    this.baseFallSpeed = 0.7,
    this.minShiftValue = 1.5,
    this.maxShiftValue = 3.0,
    double? rotationSpeed,
    double? rotationDirection,
    this.fps = 60,
  }) : _vx = 0,
       _vy = 0 {
    final Random random = Random();

    // 指向性爆発の初速
    final double magnitude = direction.len();
    final double baseAngle = atan2(direction.y, direction.x);
    final double angleOffset = (random.nextDouble() - 0.5) * spreadAngle;
    final double finalAngle = baseAngle + angleOffset;
    final double finalSpeed = magnitude + random.nextDouble() * speedVariance;
    _vx = cos(finalAngle) * finalSpeed;
    _vy = sin(finalAngle) * finalSpeed;

    // 落下フェーズのパラメータ
    _fallSpeed = random.nextDouble() + baseFallSpeed;
    _shiftValue = VRange(
      min: minShiftValue,
      max: maxShiftValue,
    ).getRandomInRange();
    _targetLength = size.width > size.height ? size.width : size.height;

    this.rotationSpeed = rotationSpeed ?? random.nextDouble() / 10 + 0.01;
    this.rotationDirection =
        rotationDirection ?? (random.nextBool() ? 1.0 : -1.0);
    rotateAxis = random.nextDouble() < 0.8
        ? Sp3dV3D(1, 1, 0).nor()
        : Sp3dV3D(-1, 1, 0).nor();
  }

  /// object speed.
  @override
  double get speed => 60 / fps;

  double _convertSineWave(double v) {
    final double value = (2 * pi * v * speed) / (_targetLength / _shiftValue);
    return sin(value);
  }

  /// ひらひら落下の速度ベクトルを計算する。
  Sp3dV3D _calcHirahira() {
    _nowPoint += 2;
    final double period = _targetLength / _shiftValue;
    if (_nowPoint * speed > period) {
      _nowPoint -= period / speed;
    }
    final double x = (_convertSineWave(_nowPoint) * _lrMovement).toDouble();
    return Sp3dV3D(0, -1 * _fallSpeed * speed, 0) + Sp3dV3D(x * speed, 0, 0);
  }

  /// 爆発の速度を経過時間分（1/120秒単位）進める。
  void _advanceBurst(double steps) {
    _vx = advanceDampedVelocity(_vx, 0, damping, steps);
    _vy = advanceDampedVelocity(_vy, gravity, damping, steps);
  }

  /// object motion velocity.
  @override
  Sp3dV3D? get velocity {
    final double steps = 2 * speed;
    if (_phase == 0) {
      // 爆発フェーズ
      _advanceBurst(steps);
      _burstFrames += steps;
      if (_burstFrames >= maxBurstFrames) {
        _phase = 1;
      }
      return Sp3dV3D(_vx, _vy, 0) * speed;
    } else if (_phase == 1) {
      // 遷移フェーズ: 爆発とひらひらをlerpでブレンド
      _advanceBurst(steps);
      _transitionFrames += steps;
      final double t = transitionFrames > 0
          ? min(_transitionFrames / transitionFrames, 1.0)
          : 1.0;
      final Sp3dV3D burstV = Sp3dV3D(_vx, _vy, 0) * speed;
      final Sp3dV3D hirahiraV = _calcHirahira();
      if (_transitionFrames >= transitionFrames) {
        _phase = 2;
      }
      // lerp: burst * (1 - t) + hirahira * t
      return (burstV * (1.0 - t)) + (hirahiraV * t);
    } else {
      // 落下フェーズ
      return _calcHirahira();
    }
  }

  /// object rotation parameter.
  @override
  double? get angularVelocity => rotationDirection * rotationSpeed * speed;
}
