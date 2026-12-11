"""Generate the new-project SQL bundle; existing deployments use migrations."""
from pathlib import Path
import argparse
import hashlib


def render(root):
    migrations = sorted((root / 'supabase/migrations').glob('*.sql'))
    if not migrations:
        raise RuntimeError('No migrations found')
    output = ['-- GENERATED: python tool/build_supabase_install.py\n'
              '-- FOR A NEW, EMPTY SUPABASE PROJECT ONLY.\n'
              '-- Existing projects apply only their missing migration files.\n'
              '-- Includes every migration in filename order; do not edit this bundle.\n']
    for path in migrations:
        content = path.read_text(encoding='utf-8-sig')
        digest = hashlib.sha256(content.encode('utf-8')).hexdigest()
        output.append(f'\n-- BEGIN MIGRATION {path.name} sha256={digest}\n'
                      + content.rstrip() + f'\n-- END MIGRATION {path.name}\n')
    return ''.join(output), len(migrations)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    content, count = render(root)
    target = root / 'supabase/fresh_install.sql'
    if args.check:
        if not target.exists() or target.read_text(encoding='utf-8') != content:
            raise SystemExit('Bundle is stale; run python tool/build_supabase_install.py')
    else:
        target.write_text(content, encoding='utf-8', newline='\n')
    print(f'Fresh-install bundle matches all {count} migrations.')


if __name__ == '__main__':
    main()
