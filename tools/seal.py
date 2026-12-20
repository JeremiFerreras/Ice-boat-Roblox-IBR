#!/usr/bin/env python3
"""Protege archivos que no deben cambiar sin querer (huella SHA-256 en tools/seal.json).

    python3 tools/seal.py             comprobar que los archivos sellados siguen intactos
    python3 tools/seal.py --reseal    aceptar un cambio deliberado y guardar las huellas nuevas

Los archivos sellados se listan en SEALED (rutas relativas a la raíz del repo). Sirve para congelar
un módulo crítico, por ejemplo la física de una demostración o una tabla de balance ya aprobada.
Los finales de línea no cuentan (Windows y Linux dan la misma huella).
"""
import argparse, hashlib, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SEAL = ROOT / 'tools' / 'seal.json'
SEALED = (
    # 'src/ReplicatedStorage/Shared/Physics/init.luau',
)

def fingerprint(name):
    source = (ROOT / name).read_bytes().replace(b'\r\n', b'\n')
    return hashlib.sha256(source).hexdigest()

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--reseal', action='store_true')
    args = parser.parse_args()
    current = {name: fingerprint(name) for name in SEALED}
    if args.reseal:
        SEAL.write_text(json.dumps(current, indent=2) + '\n', encoding='utf-8')
        print(f'Resealed {len(current)} file(s). Run the Luau tests.')
    else:
        sealed = json.loads(SEAL.read_text(encoding='utf-8')) if SEAL.exists() else {}
        changed = [name for name in SEALED if sealed.get(name) != current[name]]
        if changed:
            sys.exit('SEAL BROKEN: ' + ', '.join(changed) + ' changed. Run with --reseal if this is deliberate.')
        print(f'PASS: {len(SEALED)} sealed file(s) intact')
