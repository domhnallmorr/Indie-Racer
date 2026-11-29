"""Small read-only NR2003 DAT/PTF decoder for the supplied Richmond archive.

PTF layouts: https://github.com/619motorsports/OpenNR-Tools/tree/main/docs/formats
The binary-literal DCL implementation below is an altered Python adaptation of
Mark Adler's blast algorithm (not the original C source). ASCII-literal DCL and
unneeded descriptor classes are deliberately rejected.

blast: Copyright (C) 2003, 2012, 2013 Mark Adler.
This software is provided 'as-is', without any express or implied warranty.
In no event will the authors be held liable for any damages arising from the
use of this software.
Permission is granted to anyone to use this software for any purpose, including
commercial applications, and to alter it and redistribute it freely, subject
to the following restrictions:
1. The origin of this software must not be misrepresented; you must not claim
   that you wrote the original software. If you use this software in a product,
   an acknowledgment in the product documentation would be appreciated but is
   not required.
2. Altered source versions must be plainly marked as such, and must not be
   misrepresented as being the original software.
3. This notice may not be removed or altered from any source distribution.
"""
from pathlib import Path
import hashlib
import struct


def explode(data, expected):
    # Binary-literal DCL, following Mark Adler's blast.c algorithm/reference.
    assert data[0] == 0 and 4 <= data[1] <= 6
    pos, buffer, available = 2, 0, 0
    def bits(n):
        nonlocal pos, buffer, available
        while available < n:
            buffer |= data[pos] << available
            pos += 1
            available += 8
        result = buffer & ((1 << n)-1)
        buffer >>= n
        available -= n
        return result
    def table(repeats):
        lengths = [b & 15 for b in repeats for _ in range((b >> 4)+1)]
        return [lengths.count(i) for i in range(14)], sorted(range(len(lengths)), key=lambda i: (lengths[i],i))
    def decode(t):
        counts, symbols = t
        code = first = index = 0
        for length in range(1,14):
            code |= bits(1)^1
            count = counts[length]
            if code < first+count:
                return symbols[index+code-first]
            index += count
            first = (first+count) << 1
            code <<= 1
        raise ValueError('Invalid Huffman code')
    lengths = table([2,35,36,53,38,23])
    distances = table([2,20,53,230,247,151,248])
    base = [3,2,4,5,6,7,8,9,10,12,16,24,40,72,136,264]
    extra = [0,0,0,0,0,0,0,0,1,2,3,4,5,6,7,8]
    output = bytearray()
    while True:
        if bits(1):
            symbol = decode(lengths)
            length = base[symbol]+bits(extra[symbol])
            if length == 519:
                break
            low = 2 if length == 2 else data[1]
            distance = (decode(distances) << low)+bits(low)+1
            assert distance <= len(output)
            for _ in range(length):
                output.append(output[-distance])
        else:
            output.append(bits(8))
        assert len(output) <= expected
    assert len(output) == expected
    return bytes(output)

def read_ptf(archive, member):
    """Read one DAT member without extracting any art or executing programs."""
    raw = Path(archive).read_bytes()
    pos, end, found = 10, len(raw), None
    while pos < end:
        flags, size, stored, offset, n = struct.unpack_from('<HIIIB', raw, pos)
        name = raw[pos+15:pos+15+n].decode('ascii')
        if raw[pos+15+n] != 0 or offset+stored > len(raw):
            raise ValueError('Invalid DAT member bounds')
        end = min(end, offset)
        pos += 16+n
        if name.lower() == member.lower():
            found = (flags, size, raw[offset:offset+stored])
    if pos != end or found is None:
        raise ValueError('Missing PTF or invalid DAT directory')
    flags, size, data = found
    data = explode(data, size) if flags & 0x200 else data
    reader = Reader(data)
    track = reader.obj()
    if reader.pos != len(data) or track['class'] != 'TrackDescriptor':
        raise ValueError('Incomplete PTF track graph')
    return track, hashlib.sha256(data).hexdigest()


class Reader:
    def __init__(self,data):
        self.data,self.pos,self.objects,self.classes=data,0,{},{}
    def read(self,fmt):
        n=struct.calcsize('<'+fmt); value=struct.unpack_from('<'+fmt,self.data,self.pos);self.pos+=n
        return value[0] if len(value)==1 else value
    def skip(self,n):
        self.pos+=n
        assert self.pos<=len(self.data)
    def string(self):
        n=self.read('I');data=self.data[self.pos:self.pos+n];self.skip(n)
        return data.rstrip(b'\0').decode('ascii')
    def alloc(self,n):
        size=self.read('I');assert size==n,(self.pos,size,n)
    def group(self,always=True):
        n=self.read('I');assert n<10000
        if n or always:self.alloc(n*4)
        return [self.obj() for _ in range(n)]
    def slots(self,o):
        if o is None:return [0]*6
        if o['class']=='AppearanceDescriptor':return [int(x is not None) for x in o['textures'][:6]]
        if o['class']=='X_SectionDescriptor':
            a,h,s,b,he,se=o['values'];hb=struct.unpack('<Q',struct.pack('<d',h))[0];sb=struct.unpack('<I',struct.pack('<f',s))[0]
            return [int(a!=0),int(b!=0),int(o['curve'] or hb&0xffffff),int((hb>>24)&0xffffffff),int((hb>>56) or sb&0xffffff),int(sb>>24)]
        return [1]*6
    def trailers(self,o,wall=False):
        slots=self.slots(o)
        if any(slots[i] for i in [0,1,2,3,5]):
            self.obj()
            for i in [0,1,3,2,4,5]:
                if slots[i] and self.read('B')==0:self.skip(34 if wall else 42)
    def obj(self):
        offset=self.pos;handle=self.read('I')
        if handle==0:return None
        if handle in self.objects:return self.objects[handle]
        cls=self.read('I')
        if cls not in self.classes:self.classes[cls]=self.string()
        name=self.classes[cls];o={'class':name,'offset':offset};self.objects[handle]=o
        o['version']=self.read('I');o['name']=self.string();v=self.read('I');o['magic']=v
        if name=='TrackDescriptor':
            assert v==8
            n=self.read('i');self.skip(29);count=self.read('I');self.alloc(count*48);self.skip(count*48)
            self.obj();self.group();self.group();self.alloc(n*4);o['segments']=[self.obj() for _ in range(n)]
        elif name=='TrackDetailDescriptor':
            self.obj();self.skip(40)
            for _ in range(2):self.alloc(32);self.skip(32)
        elif name=='AppearanceDescriptor':
            o['textures']=[self.obj() for _ in range(7 if v>=2 else 6)];self.skip(100)
        elif name=='TextureDescriptor':
            o['texture']=self.string()
            if v>=2:self.skip(1)
        elif name=='TSODescriptor':
            self.string()
            if v>=2:self.string()
            if v>=3:self.skip(1)
        elif name=='TSOReferenceDescriptor':
            self.skip(48);self.obj()
            if v!=1:
                if v>=4:self.skip(4)
                flag=self.read('B')
                if v<5 or not flag:self.skip(44)
                if v!=2:self.skip(self.read('I')*40)
                if v>=6:self.string()
        elif name=='SegmentDescriptor':
            for group in ['x','f','w']:o[group]=self.group(False)
            o['kind']=self.read('i')
            if o['kind']!=-1:
                o['parameters']=self.read('6d');self.skip(2)
                for size in [12,16]:
                    n=self.read('I')
                    if n:self.alloc(n*size);self.skip(n*size)
        elif name=='X_SectionDescriptor':
            fmt='d' if v<3 else 'f';o['values']=[self.read(fmt),self.read('d'),self.read(fmt),self.read(fmt),self.read('d'),self.read(fmt)]
            o['curve']=self.read('B') if v>=2 else 0
            if v>=3:
                for _ in range(2):
                    kind=self.read('B')
                    if kind:self.skip(8)
                    if kind==2:self.skip(2)
        elif name=='F_SectionDescriptor':
            o['laterals']=self.read('2d' if v<5 else '2f');o['mode']=self.read('B') if v>=3 else 0
            if v>=4:self.skip(4)
            o['surface']=self.read('I');o['appearance']=self.obj();self.trailers(o['appearance'])
        elif name=='W_SectionDescriptor':
            o['laterals']=self.read('2d' if v<6 else '2f');o['mode']=self.read('B') if v>=3 else 0
            if v>=4:self.skip(4)
            o['profile']=self.read('6d');o['height_mode']=self.read('i')
            kind=self.read('I') if v>=7 else 0
            if kind==1:self.skip(40)
            o['surface']=self.read('I');n=self.read('I') if v>=5 else 1
            for _ in range(n):
                if v>=5:self.skip(8)
                for j in range(5):self.trailers(self.obj(),True)
        elif name=='TextureCoordsDescriptor':
            n=self.read('I');m=self.read('I')
            for _ in range(24 if m>2 else 20):
                size=self.read('I');assert size in [0,n*8];self.skip(size)
        else:raise ValueError((name,v,self.pos))
        return o

