# patch_retour_blanc_v107.py — GROSHOP mobile (à lancer depuis groshop_mobile)
# « Retour à GROSHOP » : icône et texte en blanc (requiert v104).
import sys
p = 'lib/core/supplier_mode.dart'
with open(p, encoding='utf-8', newline='') as f: raw = f.read()
crlf = '\r\n' in raw
s = raw.replace('\r\n', '\n')
a1 = "Icon(Icons.arrow_back_rounded, size: 19, color: Color(0xFF16161D)),"
a2 = "style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF16161D))),"
if 'RETOUR_BLANC_V107' in s: print('déjà appliqué'); sys.exit(0)
if s.count(a1) != 1 or s.count(a2) != 1:
    print('ERREUR ancrage introuvable (v104 appliqué ?)'); sys.exit(1)
s = s.replace(a1, "Icon(Icons.arrow_back_rounded, size: 19, color: Colors.white), // RETOUR_BLANC_V107")
s = s.replace(a2, "style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(color: Color(0x2E000000), blurRadius: 2, offset: Offset(0, 1))])),")
if crlf: s = s.replace('\n', '\r\n')
with open(p, 'w', encoding='utf-8', newline='') as f: f.write(s)
print('OK : Retour à GROSHOP en blanc')
