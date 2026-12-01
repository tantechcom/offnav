import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/course_bundle.dart';
import '../models/route_share_pass.dart';
import '../services/route_share_service.dart';
import '../theme/app_theme.dart';

/// Rota sahibi için %100 uygulama içi, süreli/kişi limitli ve geri alınabilir paylaşım paneli.
class RouteShareOwnerSheet extends StatefulWidget {
  const RouteShareOwnerSheet({
    super.key,
    required this.bundle,
  });

  final CourseBundle bundle;

  static Future<void> show(BuildContext context, CourseBundle bundle) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RouteShareOwnerSheet(bundle: bundle),
    );
  }

  @override
  State<RouteShareOwnerSheet> createState() => _RouteShareOwnerSheetState();
}

class _RouteShareOwnerSheetState extends State<RouteShareOwnerSheet> {
  final _service = RouteShareService();

  /// `48h` | `7d` | `unlimited`
  String _durationKey = '48h';

  /// `5` | `15` | `unlimited`
  String _quotaKey = '15';

  bool _creating = false;
  RouteSharePass? _latestCreated;

  Duration? get _selectedDuration {
    switch (_durationKey) {
      case '48h':
        return const Duration(hours: 48);
      case '7d':
        return const Duration(days: 7);
      default:
        return null;
    }
  }

  int? get _selectedMaxUses {
    switch (_quotaKey) {
      case '5':
        return 5;
      case '15':
        return 15;
      default:
        return null;
    }
  }

  static String _fmtDate(DateTime d) {
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _generate() async {
    setState(() => _creating = true);
    try {
      final pass = await _service.createSharePass(
        bundle: widget.bundle,
        validFor: _selectedDuration,
        maxUses: _selectedMaxUses,
        allowReshare: false,
      );
      if (!mounted) return;
      setState(() => _latestCreated = pass);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade800,
        ),
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _copyInviteText(RouteSharePass pass) async {
    final expLine = pass.expiresAt != null
        ? 'Geçerlilik: ${_fmtDate(pass.expiresAt!)} tarihine kadar'
        : 'Geçerlilik: Süresiz (Sahibi kapatana kadar)';
    final text = 'OffNav Rota Daveti — "${pass.routeName}"\n'
        'Paylaşım Kodu: ${pass.code}\n'
        '$expLine\n'
        'OffNav > Keşfet > "Paylaşım Kodu Gir" alanına bu 6 haneli kodu yazarak rotayı açabilirsin.';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Davet kodu (${pass.code}) panoya kopyalandı.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Icon(Icons.shield_outlined, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Uygulama İçi Kontrollü Paylaşım',
                      style: const TextStyle(
                        color: AppColors.onDark,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: const Text(
                  'Hassas doğa ve kamp noktalarını korumak için dışarıya .GPX dosyası verilmez. '
                  'Farklı ilden gelen arkadaşlarınıza veya konvoyunuza 6 haneli bilet üretebilir, '
                  'etkinlik bitince erişimi tek dokunuşla kapatabilirsiniz.',
                  style: TextStyle(
                    color: AppColors.label,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Erişim süresi',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _choiceChip(
                    label: '48 Saat (Etkinlik)',
                    selected: _durationKey == '48h',
                    onTap: () => setState(() => _durationKey = '48h'),
                  ),
                  _choiceChip(
                    label: '7 Gün',
                    selected: _durationKey == '7d',
                    onTap: () => setState(() => _durationKey = '7d'),
                  ),
                  _choiceChip(
                    label: 'Süresiz',
                    selected: _durationKey == 'unlimited',
                    onTap: () => setState(() => _durationKey = 'unlimited'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Kişi limiti',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _choiceChip(
                    label: 'En fazla 5 kişi',
                    selected: _quotaKey == '5',
                    onTap: () => setState(() => _quotaKey = '5'),
                  ),
                  _choiceChip(
                    label: 'En fazla 15 kişi',
                    selected: _quotaKey == '15',
                    onTap: () => setState(() => _quotaKey = '15'),
                  ),
                  _choiceChip(
                    label: 'Limitsiz',
                    selected: _quotaKey == 'unlimited',
                    onTap: () => setState(() => _quotaKey = 'unlimited'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _creating ? null : _generate,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: _creating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.confirmation_number_outlined),
                label: const Text(
                  '6 Haneli Paylaşım Bileti Üret',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (_latestCreated != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.scaffold,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary, width: 1.5),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'HAZIR PAYLAŞIM KODU',
                        style: TextStyle(
                          color: AppColors.label,
                          fontSize: 11,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        _latestCreated!.code,
                        style: const TextStyle(
                          color: AppColors.onDark,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        onPressed: () => _copyInviteText(_latestCreated!),
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Davet Metnini Kopyala'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                'Üretilen biletler',
                style: TextStyle(
                  color: AppColors.onDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              StreamBuilder<List<RouteSharePass>>(
                stream: _service.watchPassesForRoute(
                  widget.bundle.catalogCourseId,
                ),
                builder: (context, snap) {
                  final list = snap.data ?? const <RouteSharePass>[];
                  if (list.isEmpty) {
                    return const Text(
                      'Bu rota için henüz paylaşım bileti üretilmedi.',
                      style: TextStyle(color: AppColors.label, fontSize: 13),
                    );
                  }
                  return Column(
                    children: list.map((p) {
                      final active = p.isActive;
                      final quotaStr = p.maxUses != null
                          ? '${p.usedCount}/${p.maxUses} kişi'
                          : '${p.usedCount} kişi';
                      final statusStr = p.revoked
                          ? 'İptal edildi'
                          : p.isExpired
                              ? 'Süresi doldu'
                              : p.expiresAt != null
                                  ? 'Bitiş: ${_fmtDate(p.expiresAt!)}'
                                  : 'Süresiz aktif';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.chipIdle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${p.code}  ·  $quotaStr',
                                    style: TextStyle(
                                      color: active
                                          ? AppColors.onDark
                                          : AppColors.label,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$statusStr · İleri paylaşım kilitli',
                                    style: const TextStyle(
                                      color: AppColors.label,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (active) ...[
                              IconButton(
                                tooltip: 'Kodu kopyala',
                                onPressed: () => _copyInviteText(p),
                                icon: const Icon(
                                  Icons.copy_outlined,
                                  size: 19,
                                  color: AppColors.onDark,
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await _service.revokePass(p);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '${p.code} biletinin tüm erişimleri kapatıldı.',
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: Text(
                                  'Kapat',
                                  style: TextStyle(color: Colors.red.shade300),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.chipIdle,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.onDark,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 12.5,
      ),
    );
  }
}

/// Misafir sürücülerin 6 haneli rota paylaşım kodunu girdiği diyalog.
class RedeemShareCodeDialog extends StatefulWidget {
  const RedeemShareCodeDialog({super.key});

  static Future<SharedRouteEntry?> show(BuildContext context) {
    return showDialog<SharedRouteEntry>(
      context: context,
      builder: (_) => const RedeemShareCodeDialog(),
    );
  }

  @override
  State<RedeemShareCodeDialog> createState() => _RedeemShareCodeDialogState();
}

class _RedeemShareCodeDialogState extends State<RedeemShareCodeDialog> {
  final _ctrl = TextEditingController();
  final _service = RouteShareService();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final entry = await _service.redeemPassCode(_ctrl.text);
      if (!mounted) return;
      Navigator.of(context).pop(entry);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      title: const Text(
        'Rota Paylaşım Kodu Gir',
        style: TextStyle(color: AppColors.onDark, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Farklı bir ilden veya özel bir rotadan size iletilen 6 haneli OffNav kodunu girin. '
            'İlinizi değiştirmenize gerek kalmadan rota "Benimle Paylaşılanlar" bölümüne eklenir.',
            style: TextStyle(color: AppColors.label, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            textCapitalization: TextCapitalization.characters,
            maxLength: 8,
            style: const TextStyle(
              color: AppColors.onDark,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 4,
            ),
            decoration: InputDecoration(
              hintText: 'Örn: 7K9M2X',
              hintStyle: const TextStyle(
                color: AppColors.label,
                letterSpacing: 1,
                fontSize: 14,
              ),
              counterText: '',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Rotayı Ekle'),
        ),
      ],
    );
  }
}
