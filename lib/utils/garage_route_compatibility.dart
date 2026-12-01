import '../models/route_poi.dart';
import '../models/vehicle.dart';

enum CompatibilityLevel {
  compatible,
  caution,
  insufficient,
  noVehicle,
}

class RouteEquipmentSpec {
  const RouteEquipmentSpec({
    this.difficulty,
    this.recommendedTire,
    this.requiresWinch = false,
    this.requiresLowRange = false,
    this.recordedVehicleName,
    this.pois = const <RoutePoi>[],
  });

  final String? difficulty;
  final String? recommendedTire;
  final bool requiresWinch;
  final bool requiresLowRange;
  final String? recordedVehicleName;
  final List<RoutePoi> pois;

  /// Etiket girilmemiş rotalarda bile saha POI'lerinden akıllı zemin çıkarımı yapar.
  String get effectiveDifficulty {
    if (difficulty != null && difficulty!.trim().isNotEmpty) {
      return difficulty!.trim();
    }
    final riskCount = pois
        .where((p) =>
            p.category == 'quick_risk' ||
            p.category == 'mud' ||
            p.category == 'rocky' ||
            p.category == 'fallen_tree')
        .length;
    if (riskCount >= 4) return 'Zor';
    if (riskCount >= 1) return 'Orta';
    return 'Kolay–Orta';
  }

  String? get effectiveRecommendedTire {
    if (recommendedTire != null && recommendedTire!.trim().isNotEmpty) {
      return recommendedTire!.trim();
    }
    final mudCount = pois.where((p) => p.category == 'mud').length;
    final rockyCount = pois.where((p) => p.category == 'rocky').length;
    if (mudCount >= 2) return 'mt';
    if (mudCount >= 1 || rockyCount >= 1) return 'at';
    if (difficulty == 'Ekstrem') return 'extreme';
    if (difficulty == 'Zor') return 'mt';
    return null;
  }

  bool get effectiveRequiresLowRange {
    if (requiresLowRange) return true;
    return difficulty == 'Zor' || difficulty == 'Ekstrem';
  }

  bool get effectiveRequiresWinch {
    if (requiresWinch) return true;
    return difficulty == 'Ekstrem';
  }

  static String tireLabel(String? code) {
    switch (code) {
      case 'asphalt':
        return 'Asfalt';
      case 'at':
        return 'A/T';
      case 'mt':
        return 'M/T';
      case 'extreme':
        return 'Extreme';
      case 'cavus':
        return 'Çavuş';
      case 'atv_mud':
        return 'ATV Çamur';
      case 'atv_snow':
        return 'ATV Kar';
      case 'atv_summer':
        return 'ATV Yazlık';
      default:
        return 'Standart / A/T';
    }
  }
}

class RouteCompatibilityResult {
  const RouteCompatibilityResult({
    required this.level,
    required this.headline,
    this.bestVehicle,
    this.warnings = const <String>[],
    this.strengths = const <String>[],
  });

  final CompatibilityLevel level;
  final String headline;
  final Vehicle? bestVehicle;
  final List<String> warnings;
  final List<String> strengths;
}

abstract final class GarageRouteCompatibility {
  static int _tireRank(String? tire) {
    switch (tire) {
      case 'extreme':
      case 'cavus':
        return 3;
      case 'mt':
      case 'atv_mud':
        return 2;
      case 'at':
      case 'atv_snow':
        return 1;
      case 'asphalt':
      case 'atv_summer':
      default:
        return 0;
    }
  }

  static bool _hasWinch(Vehicle v) =>
      v.winch.trim().isNotEmpty && v.winch.trim() != 'none';

  static String formatVehicleSnapshot(Vehicle v) {
    final parts = <String>[];
    if (v.tireType.isNotEmpty) {
      parts.add(RouteEquipmentSpec.tireLabel(v.tireType));
    }
    if (v.lowRange) parts.add('4L');
    if (_hasWinch(v)) parts.add('Vinç');
    final name = v.name.trim().isEmpty ? 'Araç' : v.name.trim();
    return parts.isEmpty ? name : '$name (${parts.join(' · ')})';
  }

  static RouteCompatibilityResult evaluateForVehicle(
    RouteEquipmentSpec spec,
    Vehicle v,
  ) {
    final warnings = <String>[];
    final strengths = <String>[];
    var penalty = 0;

    final reqTire = spec.effectiveRecommendedTire;
    if (reqTire != null) {
      final reqRank = _tireRank(reqTire);
      final vehRank = _tireRank(v.tireType);
      if (vehRank < reqRank) {
        final diff = reqRank - vehRank;
        penalty += diff >= 2 ? 2 : 1;
        warnings.add(
          'Önerilen lastik ${RouteEquipmentSpec.tireLabel(reqTire)} '
          '(Aracında: ${RouteEquipmentSpec.tireLabel(v.tireType)}).',
        );
      } else {
        strengths.add('${RouteEquipmentSpec.tireLabel(v.tireType)} lastik uygun');
      }
    }

    if (spec.effectiveRequiresLowRange && !vehicleTypeIsAtvOrUtv(v.vehicleType)) {
      if (!v.lowRange) {
        penalty += 2;
        warnings.add('Bu rotada ağır devir (4L) öneriliyor.');
      } else {
        strengths.add('4L ağır devir mevcut');
      }
    }

    if (spec.effectiveRequiresWinch) {
      if (!_hasWinch(v)) {
        penalty += 2;
        warnings.add(
          'Kurtarma / vinç gerektirebilecek etap var; tek araç girilmemesi önerilir.',
        );
      } else {
        strengths.add('Vinç mevcut');
      }
    }

    final hasRockyPoi = spec.pois.any((p) => p.category == 'rocky');
    if (hasRockyPoi && !v.skidPlate && !v.rockSlider) {
      penalty += 1;
      warnings.add(
        'Taşlık etap işaretlenmiş — alt koruma / kaya kaydırıcı bulunmuyor.',
      );
    }

    final vName = v.name.trim().isEmpty ? 'Aracın' : v.name.trim();
    if (penalty == 0) {
      return RouteCompatibilityResult(
        level: CompatibilityLevel.compatible,
        headline: 'Garajına Uygun · $vName',
        bestVehicle: v,
        warnings: warnings,
        strengths: strengths,
      );
    }
    if (penalty <= 2) {
      return RouteCompatibilityResult(
        level: CompatibilityLevel.caution,
        headline: 'Dikkatli Girilmeli · $vName',
        bestVehicle: v,
        warnings: warnings,
        strengths: strengths,
      );
    }
    return RouteCompatibilityResult(
      level: CompatibilityLevel.insufficient,
      headline: 'Donanım Eksik / Yüksek Risk · $vName',
      bestVehicle: v,
      warnings: warnings,
      strengths: strengths,
    );
  }

  /// Kullanıcının garajındaki tüm araçları değerlendirir ve rotaya en uygun olanı seçer.
  static RouteCompatibilityResult evaluateGarage(
    RouteEquipmentSpec spec,
    List<Vehicle> garage,
  ) {
    if (garage.isEmpty) {
      return const RouteCompatibilityResult(
        level: CompatibilityLevel.noVehicle,
        headline: 'Garajda kayıtlı araç yok',
      );
    }

    RouteCompatibilityResult? best;
    var bestScore = -999;
    for (final v in garage) {
      final r = evaluateForVehicle(spec, v);
      final levelScore = switch (r.level) {
        CompatibilityLevel.compatible => 30,
        CompatibilityLevel.caution => 15,
        CompatibilityLevel.insufficient => 0,
        CompatibilityLevel.noVehicle => -10,
      };
      final score = levelScore - r.warnings.length * 3 + r.strengths.length;
      if (score > bestScore) {
        bestScore = score;
        best = r;
      }
    }
    return best!;
  }
}
