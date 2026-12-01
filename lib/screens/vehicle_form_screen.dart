import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/garage_limit_exception.dart';
import '../data/vehicle_repository.dart';
import '../models/vehicle.dart';
import '../theme/app_theme.dart';

class VehicleFormScreen extends StatefulWidget {
  const VehicleFormScreen({
    super.key,
    this.repository,
    this.initialVehicle,
  });

  final VehicleRepository? repository;
  final Vehicle? initialVehicle;

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _tireSizeCtrl = TextEditingController();
  final _tireSizeFrontCtrl = TextEditingController();
  final _tireSizeRearCtrl = TextEditingController();

  String? _vehicleType;
  String? _fuelType;
  bool _liftKit = false;
  String? _tireType;
  String? _transmission;
  bool _lowRange = false;
  bool _diffCenter = false;
  bool _diffRear = false;
  bool _diffFront = false;
  final Set<String> _comms = {};
  String? _winch;
  bool _skidPlate = false;
  bool _rockSlider = false;
  bool _compressor = false;
  bool _hiJack = false;
  final Set<String> _trunk = {};

  bool _submitting = false;

  static const _fuelTypes = [
    'Benzin',
    'Dizel',
    'LPG',
    'Elektrik',
    'Hibrit',
    'Diğer',
  ];

  bool get _isEditMode => widget.initialVehicle != null;

  bool get _isAtvUtv =>
      _vehicleType != null && vehicleTypeIsAtvOrUtv(_vehicleType!);

  @override
  void initState() {
    super.initState();
    final v = widget.initialVehicle;
    if (v == null) return;

    _vehicleType = v.vehicleType;
    _nameCtrl.text = v.name;
    _fuelType = v.fuelType;
    _liftKit = v.liftKit;
    _tireType = v.tireType;
    if (vehicleTypeIsAtvOrUtv(v.vehicleType)) {
      var f = v.tireSizeFront;
      var r = v.tireSizeRear;
      if (f.isEmpty && r.isEmpty && v.tireSize.isNotEmpty) {
        f = v.tireSize;
      }
      _tireSizeFrontCtrl.text = f;
      _tireSizeRearCtrl.text = r;
    } else {
      _tireSizeCtrl.text = v.tireSize;
    }
    _transmission = v.transmission;
    _lowRange = v.lowRange;
    _diffCenter = v.diffCenter;
    _diffRear = v.diffRear;
    _diffFront = v.diffFront;
    _comms
      ..clear()
      ..addAll(_parseComms(v.comm));
    _winch = v.winch;
    _skidPlate = v.skidPlate;
    _rockSlider = v.rockSlider;
    _compressor = v.compressor;
    _hiJack = v.hiJack;
    _trunk.addAll(v.trunkItems);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _tireSizeCtrl.dispose();
    _tireSizeFrontCtrl.dispose();
    _tireSizeRearCtrl.dispose();
    super.dispose();
  }

  String? _validateAtvTireSize(String? s) {
    final t = (s ?? '').trim();
    if (t.isEmpty) return 'Ölçü girin';
    if (!RegExp(r'^\d{2,3}x\d{1,2}-\d{1,2}$').hasMatch(t)) {
      return 'Örn: 21x10-12';
    }
    return null;
  }

  void _setVehicleType(String v) {
    final prev = _vehicleType;
    final prevAtv = prev != null && vehicleTypeIsAtvOrUtv(prev);
    final nextAtv = vehicleTypeIsAtvOrUtv(v);
    setState(() {
      _vehicleType = v;
      if (prev == v) return;
      if (prevAtv != nextAtv) {
        _tireType = null;
        if (nextAtv) {
          final single = _tireSizeCtrl.text.trim();
          if (single.isNotEmpty) {
            _tireSizeFrontCtrl.text = single;
            _tireSizeCtrl.clear();
          }
        } else {
          final f = _tireSizeFrontCtrl.text.trim();
          final r = _tireSizeRearCtrl.text.trim();
          if (f.isNotEmpty && r.isNotEmpty) {
            _tireSizeCtrl.text = f == r ? f : '$f / $r';
          } else {
            _tireSizeCtrl.text = f.isNotEmpty ? f : r;
          }
          _tireSizeFrontCtrl.clear();
          _tireSizeRearCtrl.clear();
        }
      }
    });
  }

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final missing = <String>[];
    if (_vehicleType == null) missing.add('Araç türü');
    if (_fuelType == null) missing.add('Yakıt türü');
    if (_tireType == null) missing.add('Lastik tipi');
    if (_transmission == null) missing.add('Vites türü');
    if (_comms.isEmpty) missing.add('İletişim / anten');
    if (_winch == null) missing.add('Vinç konumu');

    if (missing.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Seçim gerekli: ${missing.join(', ')}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final repo = widget.repository ?? VehicleRepository();
    final isAtv = vehicleTypeIsAtvOrUtv(_vehicleType!);
    final vehicle = Vehicle(
      vehicleType: _vehicleType!,
      name: _nameCtrl.text.trim(),
      fuelType: _fuelType!,
      liftKit: _liftKit,
      tireType: _tireType!,
      tireSize: isAtv ? '' : _tireSizeCtrl.text.trim(),
      tireSizeFront: isAtv ? _tireSizeFrontCtrl.text.trim() : '',
      tireSizeRear: isAtv ? _tireSizeRearCtrl.text.trim() : '',
      transmission: _transmission!,
      lowRange: _lowRange,
      diffCenter: _diffCenter,
      diffRear: _diffRear,
      diffFront: _diffFront,
      comm: (_comms.toList()..sort()).join(','),
      winch: _winch!,
      skidPlate: _skidPlate,
      rockSlider: _rockSlider,
      compressor: _compressor,
      hiJack: _hiJack,
      trunkItems: _trunk.toList()..sort(),
    );

    setState(() => _submitting = true);
    try {
      if (_isEditMode && widget.initialVehicle?.id != null) {
        await repo.updateVehicle(widget.initialVehicle!.id!, vehicle);
      } else {
        await repo.addVehicle(vehicle);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditMode
              ? 'Araç bilgileri güncellendi.'
              : 'Araç garaja eklendi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      if (context.mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on GarageLimitReachedException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.messageTr),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kayıt hatası: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      body: Column(
        children: [
          _header(context),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  _section(
                    'Araç Türü',
                    [
                      _chipRow(
                        [
                          _Opt('suv', 'SUV'),
                          _Opt('pickup', 'Pick-Up'),
                          _Opt('utv', 'UTV'),
                          _Opt('atv', 'ATV'),
                          _Opt('cross', 'Cross'),
                          _Opt('other', 'Diğer'),
                        ],
                        _vehicleType,
                        _setVehicleType,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _nameCtrl,
                        style: const TextStyle(color: AppColors.onDark),
                        decoration: const InputDecoration(
                          labelText: 'Aracın Adı:',
                        ),
                        validator: (s) {
                          if (s == null || s.trim().isEmpty) {
                            return 'İsim gerekli';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Yakıt türü',
                          hintText: 'Seçin…',
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _fuelType,
                            isExpanded: true,
                            hint: const Text('Yakıt türü..'),
                            items: _fuelTypes
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e,
                                    child: Text(e),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) => setState(() => _fuelType = v),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _section(
                    'Mekanik & Yürüyen Aksam',
                    [
                      _switchTile(
                        'Yükseltme',
                        'Kit ya da kupa yükseltme var mı?',
                        _liftKit,
                        (v) => setState(() => _liftKit = v),
                      ),
                      const SizedBox(height: 8),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Lastikler',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _chipRow(
                        _isAtvUtv
                            ? const [
                                _Opt('atv_snow', 'Kar'),
                                _Opt('atv_mud', 'Çamur'),
                                _Opt('atv_summer', 'Yazlık'),
                              ]
                            : const [
                                _Opt('at', 'A/T'),
                                _Opt('mt', 'M/T'),
                                _Opt('extreme', 'Extreme'),
                                _Opt('cavus', 'Çavuş'),
                                _Opt('asphalt', 'Asfalt'),
                              ],
                        _tireType,
                        (v) => setState(() => _tireType = v),
                      ),
                      const SizedBox(height: 12),
                      if (_isAtvUtv) ...[
                        TextFormField(
                          controller: _tireSizeFrontCtrl,
                          style: const TextStyle(color: AppColors.onDark),
                          decoration: const InputDecoration(
                            labelText: 'Ön lastik ölçüsü',
                            hintText: 'Örn: 21x10-12',
                          ),
                          keyboardType: TextInputType.text,
                          inputFormatters: const [
                            _AtvTireSizeInputFormatter(),
                          ],
                          validator: _validateAtvTireSize,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _tireSizeRearCtrl,
                          style: const TextStyle(color: AppColors.onDark),
                          decoration: const InputDecoration(
                            labelText: 'Arka lastik ölçüsü',
                            hintText: 'Örn: 21x10-12',
                          ),
                          keyboardType: TextInputType.text,
                          inputFormatters: const [
                            _AtvTireSizeInputFormatter(),
                          ],
                          validator: _validateAtvTireSize,
                        ),
                      ] else
                        TextFormField(
                          controller: _tireSizeCtrl,
                          style: const TextStyle(color: AppColors.onDark),
                          decoration: const InputDecoration(
                            labelText: 'Lastik Ölçüsü:',
                            hintText: 'Örn: 265/65/R17',
                          ),
                          keyboardType: TextInputType.number,
                          inputFormatters: const [_TireSizeInputFormatter()],
                        ),
                      const SizedBox(height: 16),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Vites türü',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _chipRow(
                        [
                          _Opt('manual', 'Manuel'),
                          _Opt('auto', 'Otomatik'),
                          _Opt('semi', 'Yarı Otomatik'),
                        ],
                        _transmission,
                        (v) => setState(() => _transmission = v),
                      ),
                      const SizedBox(height: 12),
                      _switchTile(
                        'Ağır Devir Modu',
                        '4L ya da arazi modu var mı?',
                        _lowRange,
                        (v) => setState(() => _lowRange = v),
                      ),
                      const SizedBox(height: 12),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Diferansiyel Kilidi',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _diffCheck(
                        'Merkez',
                        _diffCenter,
                        (v) => setState(() => _diffCenter = v),
                      ),
                      _diffCheck(
                        'Arka',
                        _diffRear,
                        (v) => setState(() => _diffRear = v),
                      ),
                      _diffCheck(
                        'Ön',
                        _diffFront,
                        (v) => setState(() => _diffFront = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _section(
                    'Kurtarma & Donanım',
                    [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'İletişim & Anten',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _multiChipRow(
                        [
                          _Opt('none', 'Yok'),
                          _Opt('handheld', 'El telsizi'),
                          _Opt('vehicle', 'Araç telsizi'),
                          _Opt('external_antenna', 'Harici anten'),
                        ],
                        _comms,
                      ),
                      const SizedBox(height: 16),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Vinç konumu',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _chipRow(
                        [
                          _Opt('none', 'Yok'),
                          _Opt('front', 'Ön'),
                          _Opt('rear', 'Arka'),
                          _Opt('both', 'Ön + Arka'),
                        ],
                        _winch,
                        (v) => setState(() => _winch = v),
                      ),
                      const SizedBox(height: 12),
                      _switchTile(
                        'Alt koruma',
                        'Alt koruma var mı',
                        _skidPlate,
                        (v) => setState(() => _skidPlate = v),
                      ),
                      _switchTile(
                        'Yan koruma barı',
                        'Kaya kaydırıcı var mı?',
                        _rockSlider,
                        (v) => setState(() => _rockSlider = v),
                      ),
                      _switchTile(
                        'Hava kompresörü',
                        'Pompa ya da kompresör var mı?',
                        _compressor,
                        (v) => setState(() => _compressor = v),
                      ),
                      _switchTile(
                        'Hi-Jack',
                        'Hi - Jack kriko var mı?',
                        _hiJack,
                        (v) => setState(() => _hiJack = v),
                      ),
                      const SizedBox(height: 12),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Bagajda neler var?',
                          style: TextStyle(
                            color: AppColors.label,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _trunkCheck(
                        'synthetic_rope',
                        'Sentetik halat',
                      ),
                      _trunkCheck('spanzet', 'Spanzet'),
                      _trunkCheck('sand_plate', 'Kum paleti'),
                      _trunkCheck('mapa_hook', 'Mapa & Kanca'),
                      _trunkCheck('pulley', 'Makara'),
                      _trunkCheck('shovel', 'Kürek'),
                      _trunkCheck('stake', 'Kazık'),
                    ],
                  ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _onSubmit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.directions_car),
                  label: Text(
                    _submitting
                        ? 'Kaydediliyor…'
                        : (_isEditMode ? 'Güncelle' : 'Garaja Ekle'),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, top + 12, 16, 16),
      color: AppColors.primary,
      child: Text(
        _isEditMode ? 'Aracı Düzenle' : 'Araç Bilgileri',
        style: TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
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
                fontSize: 16,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipRow(
    List<_Opt> options,
    String? selected,
    ValueChanged<String> onSelect,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final sel = selected == o.key;
        return InkWell(
          onTap: () => onSelect(o.key),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sel
                  ? AppColors.primary.withValues(alpha: 0.22)
                  : AppColors.chipIdle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: sel ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Text(
              o.label,
              style: TextStyle(
                color: sel ? Colors.white : AppColors.label,
                fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _multiChipRow(List<_Opt> options, Set<String> selected) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: options.map((o) {
        final sel = selected.contains(o.key);
        return InkWell(
          onTap: () {
            setState(() {
              if (o.key == 'none') {
                if (sel) {
                  selected.remove('none');
                } else {
                  selected
                    ..clear()
                    ..add('none');
                }
                return;
              }
              selected.remove('none');
              if (sel) {
                selected.remove(o.key);
              } else {
                selected.add(o.key);
              }
            });
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: sel
                  ? AppColors.primary.withValues(alpha: 0.22)
                  : AppColors.chipIdle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: sel ? AppColors.primary : AppColors.border,
              ),
            ),
            child: Text(
              o.label,
              style: TextStyle(
                color: sel ? Colors.white : AppColors.label,
                fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _switchTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(color: AppColors.onDark)),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: AppColors.label, fontSize: 13),
      ),
      value: value,
      onChanged: onChanged,
      activeThumbColor: AppColors.primary,
    );
  }

  Widget _diffCheck(String label, bool value, ValueChanged<bool> onChanged) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(color: AppColors.onDark)),
      value: value,
      onChanged: (v) => onChanged(v ?? false),
    );
  }

  Widget _trunkCheck(String key, String label) {
    final on = _trunk.contains(key);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(color: AppColors.onDark)),
      value: on,
      onChanged: (v) {
        setState(() {
          if (v == true) {
            _trunk.add(key);
          } else {
            _trunk.remove(key);
          }
        });
      },
    );
  }
}

Set<String> _parseComms(String raw) {
  if (raw.trim().isEmpty) return <String>{};
  if (raw.contains(',')) {
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
  }
  return {raw.trim()};
}

class _Opt {
  const _Opt(this.key, this.label);
  final String key;
  final String label;
}

class _TireSizeInputFormatter extends TextInputFormatter {
  const _TireSizeInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final trimmed = digits.length > 7 ? digits.substring(0, 7) : digits;
    final formatted = _format(trimmed);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  String _format(String digits) {
    if (digits.isEmpty) return '';
    if (digits.length <= 3) return digits;
    if (digits.length <= 5) {
      return '${digits.substring(0, 3)}/${digits.substring(3)}';
    }
    final width = digits.substring(0, 3);
    final ratio = digits.substring(3, 5);
    final rim = digits.substring(5);
    return '$width/$ratio/R$rim';
  }
}

/// ATV/UTV: `21x10-12` — yalnız rakam, `x`, `-`.
class _AtvTireSizeInputFormatter extends TextInputFormatter {
  const _AtvTireSizeInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final buf = StringBuffer();
    final lower = newValue.text.toLowerCase();
    for (var i = 0; i < lower.length; i++) {
      final c = lower[i];
      if (RegExp(r'[0-9x\-]').hasMatch(c)) {
        buf.write(c);
      }
    }
    var t = buf.toString();
    if (t.length > 14) t = t.substring(0, 14);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}
