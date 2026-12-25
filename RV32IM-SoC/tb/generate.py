"""Encode test sequences and independently calculate expected retirement records."""
import random,sys
rng=random.Random(int(sys.argv[1]) if len(sys.argv)>1 else 17)
mask=2**32-1
def signed(x):
    return x if x<2**31 else x-2**32
program=[]
trace=[]
regs=[0]*32
def emit(word,d=0,value=0):
    trace.append((len(program)*4,d,value&mask))
    program.append(word)
    if d: regs[d]=value&mask
def imm(d,v,s=0):
    emit((v&4095)<<20|s<<15|d<<7|19,d,regs[s]+v)
def store(s,base,offset,f=2):
    emit((offset>>5)<<25|s<<20|base<<15|f<<12|(offset&31)<<7|35)
def load(d,offset,f,value,base=0):
    emit(offset<<20|base<<15|f<<12|d<<7|3,d,value)
def calc(f,x,y):
    a,b=signed(x),signed(y)
    q=(abs(a)//abs(b))*(-1 if (a<0)!=(b<0) else 1) if b else -1
    return [x+y,x<<(y&31),int(a<b),int(x<y),x^y,x>>(y&31),x|y,x&y,
            x*y,(a*b)>>32,(a*y)>>32,(x*y)>>32,q,x//y if y else -1,
            a-q*b if b else a,x%y if y else x,x-y,a>>(y&31)][f]
def alu(d,s,t,f):
    code=f if f<16 else [0,5][f-16]
    high=32 if f>=16 else f//8
    emit(high<<25|t<<20|s<<15|(code%8)<<12|d<<7|51,d,calc(f,regs[s],regs[t]))
def branch(f,s,t,delta):
    u=delta&8191
    return ((u>>12)<<31|((u>>5)&63)<<25|t<<20|s<<15|f<<12|
            ((u>>1)&15)<<8|((u>>11)&1)<<7|99)
emit(0x1fb7,31,4096)
imm(1,65);store(1,31,4)
imm(1,42);store(1,31,0);load(2,0,2,42,31)
store(2,0,0); load(3,0,2,42);alu(4,3,2,0)
imm(5,-1);store(5,0,1,0);load(6,1,0,-1);load(7,1,4,255)
store(5,0,2,1);load(8,2,1,-1);load(9,2,5,65535)
store(4,0,64);load(9,64,2,84);load(9,0,2,0xffffff2a)
imm(10,32)
loop=len(program)
load(11,0,2,0xffffff2a);imm(10,-1,10);emit(branch(1,10,0,-8))
for i in range(30,-1,-1):
    trace.extend([(loop*4,11,0xffffff2a),(loop*4+4,10,i),(loop*4+8,0,0)])
for f,s,t in [(0,1,1),(1,1,0),(4,5,1),(5,1,5),(6,1,5),(7,5,1)]:
    emit(branch(f,s,t,8));program.append(0x00100073)
p=len(program)*4
emit(0x0080066f,12,p+4);program.append(0x00100073)
emit(0x697,13,p+8);emit(12<<20|13<<15|14<<7|103,14,p+16);program.append(0x00100073)
emit(0x800000b7,1,1<<31)
imm(2,-1)
for t in [0,2]:
    for f in range(8,16): alu(3,1,t,f)
for f in range(8):
    val=7 if f in [1,5] else -15
    emit((val&4095)<<20|2<<15|f<<12|7<<7|19,7,calc(f,regs[2],val&mask))
emit(0x40715393,7,-1)
for i in range(175):
    imm(1,rng.randrange(-2048,2048))
    imm(2,rng.randrange(-2048,2048))
    alu(3,1,2,rng.randrange(18));alu(4,3,1,rng.randrange(18))
emit(15)
program.append(0x00100073)
assert len(program)<=1024
with open("program.hex","w") as out:
    for word in program+[0]*(1024-len(program)): print(f"{word:08x}",file=out)
with open("expected.txt","w") as out:
    for row in trace: print("%08x %02x %08x"%row,file=out)
