enum BmiCategory {
  underweight('Underweight'),
  normal('Normal'),
  overweight('Overweight'),
  obese('Obese');

  const BmiCategory(this.label);
  final String label;
}

class BmiResult {
  const BmiResult(this.value, this.minWeight, this.maxWeight);
  final double value;

  /// Weight range, in kg, that gives a normal BMI at this height.
  final double minWeight, maxWeight;

  /// WHO adult cut-offs, applied to the one-decimal figure the user sees.
  BmiCategory get category {
    final v = (value * 10).round() / 10;
    if (v < 18.5) return BmiCategory.underweight;
    if (v < 25) return BmiCategory.normal;
    if (v < 30) return BmiCategory.overweight;
    return BmiCategory.obese;
  }
}

BmiResult calculateBmi(double heightCm, double weightKg) {
  final m2 = heightCm * heightCm / 10000;
  return BmiResult(weightKg / m2, 18.5 * m2, 24.9 * m2);
}

double feetToCm(double feet, double inches) => (feet * 12 + inches) * 2.54;
