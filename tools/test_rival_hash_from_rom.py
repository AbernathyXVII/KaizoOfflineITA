"""Verify early rival prediction against the Thumb instructions in this ROM.

Read-only: does not modify ROM, emulator state, bridge, or saves. The tiny
interpreter executes only the straight-line arithmetic portions of the game's
hash, rejecting unknown instructions. Captured runs then verify the index.
"""
from pathlib import Path
import random
import struct

ROOT = Path(__file__).resolve().parents[3]
ROM = (ROOT / 'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba').read_bytes()
MASK=0xffffffff
G=0x9e3779b9
C1=0x85ebca6b
C2=0xc2b2ae35

def mix(x):
    x=(x+G)&MASK
    x ^= x>>16
    x=(x*C1)&MASK
    x ^= x>>13
    x=(x*C2)&MASK
    return x ^ (x>>16)

def prediction(seed, selected, words):
    key=0x0a4b0002 ^ selected
    h=mix(seed ^ ((key<<16)&MASK) ^ (key>>1))
    if any(words):
        h=mix(h ^ ((key*G)&MASK) ^ words[0])
        h=mix(h ^ ((key<<11)&MASK) ^ words[1])
        h=mix(h ^ (key>>7) ^ words[2])
        h=mix(h ^ ((key*C1)&MASK) ^ words[3])
    return h, ((selected+1)%3, (selected+2)%3)[h%2]

def thumb_segment(start, end, r0, r1, words):
    r=[0]*16;r[0]=r0;r[1]=r1
    ptr=0x02006d9c
    def read32(addr):
        if addr==0x030055ec:return ptr
        if addr in [ptr+0x3b80+4*i for i in range(4)]:return words[(addr-ptr-0x3b80)//4]
        if 0x08000000<=addr<0x08000000+len(ROM)-3:return struct.unpack_from('<I',ROM,addr-0x08000000)[0]
        raise AssertionError(f'unexpected read {addr:08x}')
    for pc in range(start,end,2):
        h=struct.unpack_from('<H',ROM,pc)[0]
        if h&0xf800==0x4800:
            r[(h>>8)&7]=read32(0x08000000+((pc+4)&~3)+(h&255)*4)
        elif h&0xf800==0x0000:
            r[h&7]=(r[(h>>3)&7]<<((h>>6)&31))&MASK
        elif h&0xf800==0x0800:
            shift=(h>>6)&31;r[h&7]=r[(h>>3)&7]>>(shift or 32)
        elif h&0xfc00==0x1800:
            rd=h&7;rn=(h>>3)&7;rhs=((h>>6)&7) if h&0x400 else r[(h>>6)&7]
            r[rd]=(r[rn]-rhs if h&0x200 else r[rn]+rhs)&MASK
        elif h&0xf800==0x2000:r[(h>>8)&7]=h&255
        elif h&0xf800==0x6800:r[h&7]=read32(r[(h>>3)&7]+((h>>6)&31)*4)
        elif h&0xfe00==0x5800:r[h&7]=read32((r[(h>>3)&7]+r[(h>>6)&7])&MASK)
        elif h&0xffc0==0x4040:r[h&7]^=r[(h>>3)&7]
        elif h&0xffc0==0x4340:r[h&7]=(r[h&7]*r[(h>>3)&7])&MASK
        elif h&0xfc00==0x4400:
            op=(h>>8)&3;rd=(h&7)|((h>>4)&8);rs=(h>>3)&15
            if op==0:r[rd]=(r[rd]+r[rs])&MASK
            elif op==2:r[rd]=r[rs]
            else:raise AssertionError(f'unknown high-op {h:04x} @{pc:x}')
        elif h&0xfe00==0xb400:pass
        else:raise AssertionError(f'unknown instruction {h:04x} @{pc:x}')
    return r[0]

def original_hash(seed, selected, words):
    key=0x0a4b0002 ^ selected
    result=thumb_segment(0x1b5d30,0x1b5d74,seed,key,words)
    if any(words):result=thumb_segment(0x1b4e14,0x1b4f5a,result,key,words)
    return result

assert ROM[0x1d7528:0x1d752c]==bytes.fromhex('30 b5 2d 48'), 'different ROM code'
rng=random.Random(137)
for i in range(200):
    seed=rng.getrandbits(32);selected=i%3
    words=[rng.getrandbits(32) for _ in range(4)] if i%2 else [0]*4
    h, index=prediction(seed,selected,words)
    assert h==original_hash(seed,selected,words),(i,hex(h),hex(original_hash(seed,selected,words)))

words=[0x8196a933,0x1eb04488,0x1772b959,0x40b80df4]
# Four recorded and confirmed runs; indexes are 0-based: left, middle, right.
for seed, selected, expected in [(2305584229,1,2),(2216430167,0,2),(1528570033,0,1),(540926742,0,1)]:
    assert prediction(seed,selected,words)[1]==expected
print('Rival early prediction: 200 comparisons with original Thumb arithmetic, four confirmed runs OK')
