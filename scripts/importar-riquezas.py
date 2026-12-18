"""Uso: python scripts/importar-riquezas.py DIRETORIO [--narrativas arquivo.json]"""
import argparse, json, re, subprocess, os, tempfile
from pathlib import Path
from collections import Counter
root=Path(__file__).resolve().parents[1]
povos=re.findall(r"(\w+):'",(root/'riqueza-assets.js').read_text().split('people={')[1].split('}')[0])
def imagens(path):
    files={}
    for p in path.rglob('*'):
        if p.is_file() and p.suffix.lower() in ('.jpg','.jpeg','.png','.webp'):
            files.setdefault(p.stem.lower(),[]).append(p)
    for povo in povos:
        folder=root/'assets/riquezas/habitats'/povo
        for i in range(1,5):
            name=f'{povo}_nivel_0{i}'
            hits=files.get(name,[])
            if len(hits)!=1:
                print('Duplicado' if hits else 'Ausente',name)
                continue
            with tempfile.NamedTemporaryFile(dir=folder,suffix='.webp',delete=False) as tmp:
                target=Path(tmp.name)
            try:
                subprocess.run(['convert',str(hits[0].resolve())+'[0]','-auto-orient','-resize','1920x1920>','-strip','-quality','83',str(target)],check=True)
                os.replace(target,folder/(name+'.webp'))
                print('Importado',name)
            finally:target.unlink(missing_ok=True)
def narrativas(path):
    rows=json.loads(path.read_text(encoding='utf-8'))
    groups=Counter()
    traits=json.loads((root/'part23-memory.js').read_text().split('const traits=')[1].split(';')[0].replace("'",'"'))
    def text(s):return isinstance(s,str) and bool(s.strip()) and not re.search('[<>]',s)
    if len(rows)!=2000:raise ValueError('São necessárias 2.000 situações')
    prompts=set()
    for i,r in enumerate(rows):
        key=(r['people'],r['phase'])
        if key[0] not in povos or key[1] not in (1,2,3,4):raise ValueError(key)
        if not text(r['prompt']) or r['prompt'] in prompts or len(r['choices'])!=4:raise ValueError(i)
        prompts.add(r['prompt'])
        if len({c['label'] for c in r['choices']})!=4:raise ValueError(i)
        for c in r['choices']:
            if not text(c['label']) or not text(c['text']) or c['trait'] not in traits or c['quality'] not in (0,1,2):raise ValueError(i)
        groups[key]+=1
        r['id']=f"dez-{key[0]}-{key[1]}-{groups[key]}"
    if len(groups)!=40 or set(groups.values())!={50}:raise ValueError('Distribuição incompleta')
    out=root/'natureza.js'
    tmp=out.with_suffix('.tmp')
    tmp.write_text('globalThis.NaturezaDez='+json.dumps(rows,ensure_ascii=True)+';\n')
    tmp.replace(out)
if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('pasta',type=Path,nargs='?')
    parser.add_argument('--narrativas',type=Path)
    args=parser.parse_args()
    if args.pasta:imagens(args.pasta)
    if args.narrativas:narrativas(args.narrativas)
