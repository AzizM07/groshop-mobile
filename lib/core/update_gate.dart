import 'package:groshop/core/gs_icons.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:groshop/core/i18n/text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api/api_client.dart';
import '../data/storage/shared_preferences_provider.dart';
import 'app_update.dart';
import 'theme.dart';

/// Placé au-dessus de toute l'app (MaterialApp.builder) :
/// • mise à jour OBLIGATOIRE → écran bloquant (pas de retour possible) ;
/// • mise à jour CONSEILLÉE → bandeau en bas avec « Plus tard ».
/// Vérifie au démarrage et quand l'app revient au premier plan (max 1×/30 min).
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate> with WidgetsBindingObserver {
  void _check({bool force = false}) =>
      AppUpdate.check(ref.read(dioProvider), ref.read(sharedPreferencesProvider), force: force);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _check(force: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Bloqué : on revérifie à chaque retour (l'utilisateur revient peut-être du store).
      _check(force: AppUpdate.level.value == UpdateLevel.force);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateLevel>(
      valueListenable: AppUpdate.level,
      builder: (context, level, _) {
        if (level == UpdateLevel.force) {
          // L'app reste montée (Offstage) : rien n'est perdu si le serveur
          // abaisse ensuite la version minimale.
          return Stack(children: [
            Offstage(child: TickerMode(enabled: false, child: widget.child)),
            const Positioned.fill(child: _ForceUpdateScreen()),
          ]);
        }
        if (level == UpdateLevel.soft) {
          return Stack(children: [
            widget.child,
            Positioned(
              left: 12,
              right: 12,
              bottom: MediaQuery.viewPaddingOf(context).bottom + 66,
              child: _SoftUpdateBanner(
                onLater: () => AppUpdate.dismissSoft(ref.read(sharedPreferencesProvider)),
              ),
            ),
          ]);
        }
        return widget.child;
      },
    );
  }
}

Future<void> _openStore(BuildContext context) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(AppUpdate.storeUrl), mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text("Impossible d'ouvrir le store.")));
  }
}

class _ForceUpdateScreen extends StatelessWidget {
  const _ForceUpdateScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(color: AppColors.primarySoft, shape: BoxShape.circle),
                      child: const Icon(GsIcons.download, size: 42, color: AppColors.primary),
                    ),
                    const SizedBox(height: 22),
                    Text('Mise à jour requise',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(size: 22, weight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Text(
                      'Une nouvelle version de GROSHOP est nécessaire pour continuer. La mise à jour ne prend qu’un instant.',
                      textAlign: TextAlign.center,
                      style: AppTheme.body(size: 15, color: AppColors.muted),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => _openStore(context),
                        child: Text('Mettre à jour',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.body(size: 16, weight: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    );
  }
}

class _SoftUpdateBanner extends StatelessWidget {
  const _SoftUpdateBanner({required this.onLater});
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(GsIcons.download, size: 22, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Nouvelle version disponible',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 14.5, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('Mettez à jour pour profiter des dernières améliorations.',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body(size: 13, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                TextButton(
                  onPressed: onLater,
                  child: Text('Plus tard', style: AppTheme.body(size: 14, color: AppColors.muted)),
                ),
                TextButton(
                  onPressed: () => _openStore(context),
                  child: Text('Mettre à jour',
                      style: AppTheme.body(size: 14, weight: FontWeight.w700, color: AppColors.primary)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
