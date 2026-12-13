import 'package:flutter/widgets.dart';

import 'i18n.dart';

/// Met un bloc de CONTENU (carte produit…) en lecture droite → gauche quand
/// la langue est l'arabe. L'architecture de l'app (onglets, barre du bas,
/// en-tête, ordre des colonnes) reste toujours de gauche à droite.
class ContentDirection extends StatelessWidget {
  const ContentDirection({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (I18n.lang.value != 'ar') return child;
    return Directionality(textDirection: TextDirection.rtl, child: child);
  }
}

/// Recharge automatiquement les données d'un écran quand la langue change
/// (les noms de produits, catégories… viennent du serveur dans la langue active).
mixin LangReload<T extends StatefulWidget> on State<T> {
  /// Appelé (écran toujours affiché) après un changement de langue.
  void onLangChanged();

  late final VoidCallback _langListener = () {
    if (mounted) onLangChanged();
  };

  @override
  void initState() {
    super.initState();
    I18n.lang.addListener(_langListener);
  }

  @override
  void dispose() {
    I18n.lang.removeListener(_langListener);
    super.dispose();
  }
}
