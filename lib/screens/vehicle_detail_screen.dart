import 'package:flutter/material.dart';

import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';
import 'vehicle_form_screen.dart';

class VehicleDetailScreen extends StatelessWidget {
  const VehicleDetailScreen({super.key, required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(v.name.isNotEmpty ? v.name : 'Araç'),
        actions: [
          IconButton(
            tooltip: 'Düzenle',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => VehicleFormScreen(initialVehicle: v),
                ),
              );
            },
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Sil',
            onPressed: () => _confirmDelete(context, v),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section('Araç türü & kimlik', [
            _row('Tür', _vehicleType(v.vehicleType)),
            _row('Yakıt', v.fuelType),
          ]),
          _section('Mekanik & yürüyen', [
            _row('Yükseltme', v.liftKit ? 'Var' : 'Yok'),
            _row('Lastik tipi', _tireType(v.tireType)),
            if (vehicleTypeIsAtvOrUtv(v.vehicleType)) ...[
              _row(
                'Ön lastik',
                _atvFrontSize(v),
              ),
              _row(
                'Arka lastik',
                _atvRearSize(v),
              ),
            ] else
              _row('Lastik ölçüsü', v.tireSize.isEmpty ? '—' : v.tireSize),
            _row('Vites', _transmission(v.transmission)),
            _row('Ağır devir (4L)', v.lowRange ? 'Var' : 'Yok'),
            _row(
              'Diferansiyel',
              [
                if (v.diffCenter) 'Merkez',
                if (v.diffRear) 'Arka',
                if (v.diffFront) 'Ön',
              ].join(', ').ifEmpty('—'),
            ),
          ]),
          _section('Kurtarma & donanım', [
            _row('İletişim / anten', _comm(v.comm)),
            _row('Vinç', _winch(v.winch)),
            _row('Alt koruma', v.skidPlate ? 'Var' : 'Yok'),
            _row('Yan koruma', v.rockSlider ? 'Var' : 'Yok'),
            _row('Kompresör', v.compressor ? 'Var' : 'Yok'),
            _row('Hi-Jack', v.hiJack ? 'Var' : 'Yok'),
            _row('Bagaj', v.trunkItems.map(_trunkLabel).join(', ').ifEmpty('—')),
          ]),
        ],
      ),
    );
  }

  String _atvFrontSize(Vehicle v) {
    if (v.tireSizeFront.isNotEmpty) return v.tireSizeFront;
    if (v.tireSize.isNotEmpty) return v.tireSize;
    return '—';
  }

  String _atvRearSize(Vehicle v) {
    if (v.tireSizeRear.isNotEmpty) return v.tireSizeRear;
    return '—';
  }

  Future<void> _confirmDelete(BuildContext context, Vehicle v) async {
    final id = v.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aracı sil'),
        content: const Text('Bu aracı garajdan kaldırmak istiyor musun?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    try {
      await VehicleRepository().deleteVehicle(id);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Araç silindi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Araç silinemedi: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _section(String title, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: AppColors.cardTitleBg,
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: rows),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              k,
              style: const TextStyle(
                color: AppColors.label,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              val,
              style: const TextStyle(color: AppColors.onDark, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  static String _vehicleType(String k) {
    switch (k) {
      case 'suv':
        return 'SUV';
      case 'pickup':
        return 'Pick-Up';
      case 'utv':
        return 'UTV';
      case 'atv':
        return 'ATV';
      case 'cross':
        return 'Cross';
      case 'other':
        return 'Diğer';
      default:
        return k.isEmpty ? '—' : k;
    }
  }

  static String _tireType(String k) {
    switch (k) {
      case 'at':
        return 'A/T';
      case 'mt':
        return 'M/T';
      case 'extreme':
        return 'Extreme';
      case 'cavus':
        return 'Çavuş';
      case 'asphalt':
        return 'Asfalt';
      case 'atv_snow':
        return 'Kar';
      case 'atv_mud':
        return 'Çamur';
      case 'atv_summer':
        return 'Yazlık';
      default:
        return k.isEmpty ? '—' : k;
    }
  }

  static String _transmission(String k) {
    switch (k) {
      case 'manual':
        return 'Manuel';
      case 'auto':
        return 'Otomatik';
      case 'semi':
        return 'Yarı otomatik';
      default:
        return k.isEmpty ? '—' : k;
    }
  }

  static String _comm(String k) {
    if (k.trim().isEmpty) return '—';
    final keys = k.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty);
    final labels = keys.map(_commLabel).toList(growable: false);
    if (labels.isEmpty) return '—';
    return labels.join(', ');
  }

  static String _commLabel(String k) {
    switch (k) {
      case 'none':
        return 'Yok';
      case 'handheld':
        return 'El telsizi';
      case 'vehicle':
        return 'Araç telsizi';
      case 'external_antenna':
        return 'Harici anten';
      default:
        return k;
    }
  }

  static String _winch(String k) {
    switch (k) {
      case 'none':
        return 'Yok';
      case 'front':
        return 'Ön';
      case 'rear':
        return 'Arka';
      case 'both':
        return 'Ön + arka';
      default:
        return k.isEmpty ? '—' : k;
    }
  }

  static String _trunkLabel(String key) {
    switch (key) {
      case 'synthetic_rope':
        return 'Sentetik halat';
      case 'spanzet':
        return 'Spanzet';
      case 'sand_plate':
        return 'Kum paleti';
      case 'mapa_hook':
        return 'Mapa & Kanca';
      case 'pulley':
        return 'Makara';
      case 'shovel':
        return 'Kürek';
      case 'stake':
        return 'Kazık';
      default:
        return key;
    }
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
