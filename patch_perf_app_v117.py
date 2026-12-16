# patch_perf_app_v117.py — app : fluidité / rapidité (PERF_V117)
#   1. product_card.dart : retire un filtre de couleur « neutre » + Opacity(1) autour de CHAQUE photo produit
#      (ColorFiltered force une couche hors-écran par carte pendant le défilement) -> défilement plus fluide
#   2. main.dart : Firebase s'initialise EN PARALLÈLE de dio / préférences / langue (au lieu d'attendre l'un après l'autre)
#   3. splash : attente minimale 800 -> 500 ms et fondu 400 -> 250 ms (l'accueil apparaît ~450 ms plus tôt)
import io, os, sys
root = os.getcwd()
edits = {}
def edit(rel, old, new, what):
    p = os.path.join(root, rel)
    if not os.path.exists(p): print('ERREUR fichier introuvable :', rel); sys.exit(1)
    if rel not in edits:
        with io.open(p, 'r', encoding='utf-8', newline='') as f: s = f.read()
        edits[rel] = [s.replace('\r\n', '\n'), '\r\n' if '\r\n' in s else '\n']
    if edits[rel][0].count(old) != 1: print('ERREUR ancrage introuvable :', rel, '->', what); sys.exit(1)
    edits[rel][0] = edits[rel][0].replace(old, new)

mp = os.path.join(root, 'lib/main.dart')
if os.path.exists(mp):
    with io.open(mp, 'r', encoding='utf-8', newline='') as f:
        if 'PERF_V117' in f.read(): print('deja applique'); sys.exit(0)

P = 'lib/widgets/product_card.dart'
edit(P,
 "                    Opacity(\n"
 "                      // Rupture : la photo reste normale (seule l'étiquette « Rupture » le signale)\n"
 "                      opacity: 1,\n"
 "                      child: ColorFiltered(\n"
 "                        colorFilter: const ColorFilter.mode(Colors.transparent, BlendMode.dst),\n"
 "                        child: Container(\n",
 "                    // PERF_V117 : photo directe (rupture : la photo reste normale, seule l'étiquette « Rupture » le signale)\n"
 "                    Container(\n", 'carte tete')
edit(P,
 "                        ),\n                      ),\n                    ),\n                  ]),\n",
 "                    ),\n                  ]),\n", 'carte queue')

M = 'lib/main.dart'
edit(M,
 "  var firebaseReady = false;\n  try {\n    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);\n    firebaseReady = true;\n  } catch (e) {\n    debugPrint('🔔 Firebase non initialisé : $e');\n  }\n",
 "  // PERF_V117 : démarre tout de suite, en parallèle du reste (attendu plus bas)\n"
 "  final firebaseF = Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)\n"
 "      .then((_) => true)\n"
 "      .catchError((Object e) {\n"
 "    debugPrint('🔔 Firebase non initialisé : $e');\n"
 "    return false;\n"
 "  });\n", 'firebase')
edit(M, "  await updateF;\n", "  await updateF;\n  final firebaseReady = await firebaseF;\n", 'await firebase')

S = 'lib/features/splash/splash_screen.dart'
edit(S, "      Future.delayed(const Duration(milliseconds: 800)),", "      Future.delayed(const Duration(milliseconds: 500)),", 'splash min')
edit(S, "    await Future.delayed(const Duration(milliseconds: 400));\n    if (!mounted) return;\n    final auth",
        "    await Future.delayed(const Duration(milliseconds: 250));\n    if (!mounted) return;\n    final auth", 'splash fondu attente')
edit(S, "          opacity: _fadeOut ? 0 : 1,\n          duration: const Duration(milliseconds: 400),",
        "          opacity: _fadeOut ? 0 : 1,\n          duration: const Duration(milliseconds: 250),", 'splash fondu anim')

for rel, (s, n) in edits.items():
    with io.open(os.path.join(root, rel), 'w', encoding='utf-8', newline='') as f: f.write(s.replace('\n', n))
    print('OK', rel)
print('Termine.')
