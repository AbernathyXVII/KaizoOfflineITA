"""Independent ARM Thumb execution of the ROM rival RNG hash on saved RAM.
No external emulator, mutation of ROM or user files. Verifies a Python formula.
"""
from pathlib import Path
import struct
ROM=Path('outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba').read_bytes()
ROOT=Path(r'C:\Users\Utente\AppData\Local\KaizoIronmonRunDesk')
MASK=0xffffffff

def mix(v):
    v=(v+0x9e3779b9)&MASK;v^=v>>16;v=v*0x85ebca6b&MASK;v^=v>>13;v=v*0xc2b2ae35&MASK;v^=v>>16
    return v

def formula(seed,salt,words):
    h=mix(seed ^ ((salt<<16)&MASK) ^ (salt>>1))
    if any(words):
        for extra in [words[0]^((salt*0x9e3779b9)&MASK),words[1]^((salt<<11)&MASK),words[2]^(salt>>7),words[3]^((salt*0x85ebca6b)&MASK)]:
            h=mix(h^extra)
    return h

def thumb_hash(seed,salt,words):
    ram={0x030055ec:0x02006000, 0x02006000+0x3b80:words[0],0x02006000+0x3b84:words[1],0x02006000+0x3b88:words[2],0x02006000+0x3b8c:words[3]}
    r=[0]*16;r[0]=seed;r[1]=salt;r[2]=1;r[13]=0x03007f00;r[14]=0xffff0001;r[15]=0x081b5d30
    z=False
    def read32(addr):
        if 0x08000000<=addr<0x08000000+len(ROM)-3:return struct.unpack_from('<I',ROM,addr-0x08000000)[0]
        return ram.get(addr,0)
    for _ in range(500):
        pc=r[15];off=pc-0x08000000;h=struct.unpack_from('<H',ROM,off)[0];r[15]+=2
        if h&0xf800==0x4800: rd=(h>>8)&7;r[rd]=read32(((pc+4)&~3)+(h&255)*4)
        elif h&0xff00==0xb500:
            regs=[i for i in range(8) if h>>i&1]+([14] if h&0x100 else [])
            r[13]-=4*len(regs)
            for i,reg in enumerate(regs):ram[r[13]+4*i]=r[reg]
        elif h&0xff00==0xbc00:
            regs=[i for i in range(8) if h>>i&1]
            for i,reg in enumerate(regs):r[reg]=read32(r[13]+4*i)
            r[13]+=4*len(regs)
        elif h&0xff87==0x4700:
            target=r[(h>>3)&15]&~1
            if target==0xffff0000:return r[0]
            r[15]=target
        elif h&0xf800==0x0000:
            rd,rs,k=h&7,(h>>3)&7,(h>>6)&31;r[rd]=(r[rs]<<k)&MASK
        elif h&0xf800==0x0800:
            rd,rs,k=h&7,(h>>3)&7,(h>>6)&31;r[rd]=r[rs]>>(k or 32)
        elif h&0xf800==0x1800:
            rd,rs,rn=h&7,(h>>3)&7,(h>>6)&7; v=rn if h&0x400 else r[rn];r[rd]=(r[rs]-v if h&0x200 else r[rs]+v)&MASK
        elif h&0xf800==0x2000:r[(h>>8)&7]=h&255
        elif h&0xf800==0x2800:z=(r[(h>>8)&7] == (h&255))
        elif h&0xf000==0xd000 and h&0xf00!=0xf00:
            cond=(h>>8)&15; assert cond in (0,1),hex(pc)
            if (z if cond==0 else not z):
                delta=h&255;delta-=256 if delta&128 else 0;r[15]=pc+4+delta*2
        elif h&0xf800==0xe000:
            delta=h&2047;delta-=2048 if delta&1024 else 0;r[15]=pc+4+delta*2
        elif h&0xf800==0xf000:
            low=struct.unpack_from('<H',ROM,off+2)[0];assert low&0xf800==0xf800
            delta=((h&2047)<<12)|((low&2047)<<1);delta-=1<<23 if delta&(1<<22) else 0
            r[14]=(pc+4)|1;r[15]=pc+4+delta
        elif h&0xfc00==0x4000:
            op,rd,rs=(h>>6)&15,h&7,(h>>3)&7
            if op==1:r[rd]^=r[rs]
            elif op==12:r[rd]|=r[rs];z=(r[rd]==0)
            elif op==13:r[rd]=r[rd]*r[rs]&MASK
            else:raise ValueError((hex(pc),hex(h),'alu'))
        elif h&0xfc00==0x4400:
            op=(h>>8)&3;rd=(h&7)|((h>>4)&8);rs=(h>>3)&15
            if op==0:r[rd]=(r[rd]+r[rs])&MASK
            elif op==2:r[rd]=r[rs]
            else:raise ValueError((hex(pc),hex(h),'hi'))
        elif h&0xf800==0x6800:r[h&7]=read32(r[(h>>3)&7]+((h>>6)&31)*4)
        elif h&0xfe00==0x5800:r[h&7]=read32(r[(h>>3)&7]+r[(h>>6)&7])
        else:raise ValueError((hex(pc),hex(h),'unknown'))
    raise RuntimeError('instruction limit')

for n,offset,actual in [('rival-early-1796581709-46224-1-before.bin',8,551),('starter-probe-scelta-1796560008-67448-1.bin',16,521),('rival-early-1796633338-2503-1-before.bin',8,477)]:
    d=(ROOT/n).read_bytes()[offset:];p=struct.unpack_from('<I',d,0x40000+0x55ec)[0]-0x02000000
    seed=struct.unpack_from('<I',d,p+0x3b68)[0];words=struct.unpack_from('<4I',d,p+0x3b80);chosen=struct.unpack_from('<H',d,p+0x31fc)[0];species=struct.unpack_from('<3H',d,p+0x31f4);salt=0x0a4b0002^chosen
    expected=formula(seed,salt,words);actual_hash=thumb_hash(seed,salt,words)
    assert expected==actual_hash,(hex(expected),hex(actual_hash))
    predicted=species[(chosen+1+(actual_hash%2))%3]
    assert predicted==actual,(n,predicted,actual)
    print(n,hex(actual_hash),'rival',predicted,'OK')
print('Formula matches ROM Thumb instructions for all three real samples.')

import random
rng=random.Random(8788)
for selected in range(3):
    for _ in range(150):
        seed=rng.getrandbits(32); salt=0x0a4b0002^selected
        words=tuple(rng.getrandbits(32) for i in range(4))
        assert formula(seed,salt,words)==thumb_hash(seed,salt,words)
        assert formula(seed,salt,(0,0,0,0))==thumb_hash(seed,salt,(0,0,0,0))
print('Additional 900 randomized ROM instruction comparisons OK.')
