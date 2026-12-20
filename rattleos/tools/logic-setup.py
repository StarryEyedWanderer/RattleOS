from pathlib import Path
import sys,re,hashlib
repo=Path(sys.argv[1])
out=Path(sys.argv[2])
special={'std':'lib','native':'lib/native','collections':'port/collections','seplogic':'port/seplogic','text':'lib/native-text','reals':'lib/reals'}
build=(repo/'rattle/bazel/BUILD.bazel').read_text()
matches=re.findall(r'"//(antt:[^"]+|logic/[^"]+)":\s*"([^"]+)"',build)
args=[]
rows=[]
for label,name in matches:
    relative=Path('antt')/special[name]/'src' if label.startswith('antt:') else Path('rattle')/label.split(':')[0]/'src'
    if name=="RattleCallTable": relative=Path("rattle/build/call-table/src")
    root=repo/relative
    files=sorted(p.relative_to(root).as_posix() for p in root.rglob('*.antt') if p.is_file())
    assert files, (name,root)
    contents=b''.join((root/p).read_bytes()+b'\0' for p in files)
    digest=hashlib.sha256(len(contents).to_bytes(8,'little')+contents).hexdigest()
    rows.append(' '.join([name,digest,*files]))
    args.append(f'{name}=/src/{relative.as_posix()}')
out.mkdir(parents=True,exist_ok=True)
(out/'logic.hashes').write_text('\n'.join(rows)+'\n')
(out/'logic.args').write_text('\n'.join(args)+'\n')
print(f'Prepared {len(args)} libraries.')
