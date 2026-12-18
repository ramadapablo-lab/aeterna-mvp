"""Teste em pasta temporária sem alterar o catálogo da aplicação."""
from pathlib import Path
from tempfile import TemporaryDirectory
import base64,shutil,json,subprocess,sys
with TemporaryDirectory() as tmp:
    root=Path(tmp)
    for f in ['natureza.js','part23-memory.js','riqueza-assets.js','scripts/importar-riquezas.py']:
        (root/f).parent.mkdir(exist_ok=True)
        shutil.copy(f,root/f)
    src=root/'entrada'
    src.mkdir()
    png=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
    for name in ['alvor_nivel_01.png','nyxel_nivel_02.png','nyxel_nivel_02.jpg']:(src/name).write_bytes(png)
    (root/'assets/riquezas/habitats/alvor').mkdir(parents=True)
    cmd=[sys.executable,str(root/'scripts/importar-riquezas.py')]
    result=subprocess.check_output(cmd+[str(src)],text=True)
    assert result.count('Ausente')==38 and 'Duplicado nyxel_nivel_02' in result
    assert (root/'assets/riquezas/habitats/alvor/alvor_nivel_01.webp').read_bytes()[8:12]==b'WEBP'
    src_file=root/'test.json'
    src_file.write_text('[]')
    before=(root/'natureza.js').read_bytes()
    assert subprocess.run(cmd+['--narrativas',str(src_file)],capture_output=True).returncode!=0
    assert (root/'natureza.js').read_bytes()==before
    print('OK • WebP, ausências, duplicidade e rejeição de catálogo incompleto')
