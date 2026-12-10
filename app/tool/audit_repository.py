"""Scan tracked files or every reachable Git blob without printing credentials.

Run from app/: python tool/audit_repository.py [--history]
Only paths, finding categories and short content fingerprints are reported.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import subprocess

PATTERNS = {
    'private_key': rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    'github_token': rb'\b(?:ghp_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{50,})',
    'google_api_key': rb'\bAIza[0-9A-Za-z_-]{35}\b',
    'aws_access_key': rb'\bAKIA[A-Z0-9]{16}\b',
    'supabase_secret_key': rb'\bsb_secret_[A-Za-z0-9_-]{20,}',
    'supabase_public_key': rb'\bsb_publishable_[A-Za-z0-9_-]{20,}',
    'google_service_account': rb'"type"\s*:\s*"service_account"',
    'deployment_url': rb'https://[a-z0-9]{20}\.supabase\.co',
}


def git(*args):
    return subprocess.check_output(['git', *args], cwd=Path(__file__).resolve().parents[1])


def inspect(path, data, oid=None):
    if b'\0' in data[:4096]:
        return []
    findings = []
    for name, pattern in PATTERNS.items():
        for match in re.finditer(pattern, data):
            findings.append({'path':path, 'kind':name, 'fingerprint':hashlib.sha256(match[0]).hexdigest()[:12], 'blob':oid})
    for match in re.finditer(rb'eyJ[A-Za-z0-9_-]+\.([A-Za-z0-9_-]+)\.[A-Za-z0-9_-]+', data):
        try:
            payload=json.loads(base64.urlsafe_b64decode(match[1]+b'='*(-len(match[1])%4)))
            if payload.get('role') in ('anon','service_role'):
                findings.append({'path':path,'kind':'supabase_'+payload['role']+'_jwt','fingerprint':hashlib.sha256(match[0]).hexdigest()[:12],'blob':oid})
        except (ValueError, TypeError):pass
    return findings


def main():
    parser=argparse.ArgumentParser();parser.add_argument('--history',action='store_true');parser.add_argument('--output',default='build/repository-audit.json');args=parser.parse_args()
    findings=[];count=0
    if args.history:
        entries=git('rev-list','--objects','--all').decode('utf-8').splitlines()
        blobs=subprocess.Popen(['git','cat-file','--batch'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,cwd=Path(__file__).resolve().parents[1])
        try:
            for entry in entries:
                oid,_,path=entry.partition(' ')
                blobs.stdin.write((oid+'\n').encode());blobs.stdin.flush()
                header=blobs.stdout.readline().split();size=int(header[2]);data=blobs.stdout.read(size);blobs.stdout.read(1)
                if header[1]==b'blob':count+=1;findings.extend(inspect(path,data,oid))
        finally:blobs.stdin.close();blobs.wait()
    else:
        root=Path(git('rev-parse','--show-toplevel').decode().strip())
        for name in git('ls-files','--full-name','-z','--',':/').decode().split('\0'):
            if not name:continue
            p=root/name
            if not p.is_file():continue
            count+=1;findings.extend(inspect(name,p.read_bytes()))
    result={'scope':'reachable-history' if args.history else 'tracked-working-tree','files_or_blobs':count,'findings':findings}
    output=Path(args.output);output.parent.mkdir(parents=True,exist_ok=True);output.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(result,indent=2));return bool(findings)


if __name__=='__main__':raise SystemExit(main())
