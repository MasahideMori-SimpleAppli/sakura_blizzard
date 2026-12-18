import 'dart:math';

/// 漸化式 v' = damping * (v - gravity) を steps 回（小数可）適用した結果を返す。
/// 不動点 v* = -gravity * damping / (1 - damping) を用いて厳密に計算するため、
/// steps の刻み方（fps）によらず同じ時間経過で同じ値になる。
double advanceDampedVelocity(
  double v,
  double gravity,
  double damping,
  double steps,
) {
  if (damping == 1) {
    return v - gravity * steps;
  }
  final double fixedPoint = -gravity * damping / (1 - damping);
  return fixedPoint + pow(damping, steps) * (v - fixedPoint);
}
