# patch_msg_orange_app_v112.py — Messages (app) : plus d'orange foncé, uniquement #FF8A00
import io, os, sys
F = os.path.join('lib', 'features', 'supplier', 'supplier_messages_screen.dart')
if not os.path.exists(F): print('ERREUR fichier introuvable :', F); sys.exit(1)
with io.open(F, 'r', encoding='utf-8', newline='') as f: s = f.read()
n = s.count('0xFFB35400')
if n == 0: print('deja applique'); sys.exit(0)
s = s.replace('0xFFB35400', '0xFFFF8A00')
with io.open(F, 'w', encoding='utf-8', newline='') as f: f.write(s)
print('OK', F, '(', n, 'remplacements )'); print('Termine.')
