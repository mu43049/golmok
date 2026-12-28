import os,sys,struct,hashlib
src,out=sys.argv[1:3]
fs=[]
for r,d,f in os.walk(src):
    d[:]=[x for x in d if not x.startswith('.')]
    for x in sorted(f):
        if x.endswith(('.md','.txt')): continue
        p=os.path.join(r,x); fs.append(('res://'+os.path.relpath(p,src),open(p,'rb').read()))
ent=b'';ofs=0;blob=b''
for n,b in fs:
    p=n.encode(); p+=b'\0'*(-len(p)%4)
    ent+=struct.pack('<I',len(p))+p+struct.pack('<QQ',ofs,len(b))+hashlib.md5(b).digest()+struct.pack('<I',0)
    b+=b'\0'*(-len(b)%16); blob+=b; ofs+=len(b)
h=4+4*4+4+8+64+4
base=h+len(ent); pad=-base%16
open(out,'wb').write(b'GDPC'+struct.pack('<IIIIIQ',2,4,5,1,0,base+pad)+b'\0'*64+struct.pack('<I',len(fs))+ent+b'\0'*pad+blob)
print(len(fs),'files',base+pad+ofs)
