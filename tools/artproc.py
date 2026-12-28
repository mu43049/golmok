import glob,os,sys
from PIL import Image
import numpy as np
S='/home/claude/art_in/';O='/home/claude/golmok/assets/art/'
keep={'ui_bar_yes.png','ui_bar_no.png','ui_bar_pending.png','ui_bar_mark.png'}
for f in glob.glob(O+'*'):
    if os.path.basename(f) not in keep: os.remove(f)
tot=0
for f in sorted(glob.glob(S+'*/*.png')):
    n=os.path.basename(f)[:-4]; im=Image.open(f)
    if n.startswith('bg_'):
        im.convert('RGB').save(O+n+'.webp',quality=80,method=6)
    elif n.startswith('ui_'):
        im=im.convert('RGBA')
        if n=='ui_tabbar': im=im.crop((140,9,940,183))
        im.save(O+n+'.png',optimize=True)
    else:
        im=im.convert('RGBA'); w=max(im.size)
        lim=512 if n.startswith(('ch_','doc_','fx_')) else 1000 if n.startswith('logo') else 160 if n.startswith('ic_') else 512 if n=='app_icon' else (640 if w>512 else 320)
        if w>lim: im=im.resize((round(im.width*lim/w),round(im.height*lim/w)),Image.LANCZOS)
        im.save(O+n+'.webp',quality=88,method=6,alpha_quality=90)
for f in glob.glob(O+'*'): tot+=os.path.getsize(f)
print(len(glob.glob(O+'*')),'files',tot//1024,'KB')
x=np.array(Image.open(S+'art_4/prop_sign_saebyeok.png').convert('RGBA'))[:,:,3]; ys,xs=np.where(x>20); print('sign bbox',xs.min(),xs.max(),ys.min(),ys.max())
x=np.array(Image.open(S+'art_1/logo_golmok.png').convert('RGBA'))[:,:,3]; ys,xs=np.where(x>20); print('logo bbox',xs.min(),xs.max(),ys.min(),ys.max())
