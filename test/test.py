# SPDX-License-Identifier: Apache-2.0
import cmath
import math
import random
import cocotb
from cocotb.triggers import Timer

def expected(samples):
    return tuple(round(abs(sum(x*cmath.exp(-2j*math.pi*k*n/24) for n,x in enumerate(samples)))**2) for k in (4,8))

@cocotb.test()
async def test_vibracore(dut):
    dut.clk.value=0
    dut.rst_n.value=0
    dut.ena.value=1
    dut.uio_in.value=0
    dut.ui_in.value=0

    async def tick(v=0):
        dut.clk.value=0
        dut.ui_in.value=v
        await Timer(500,unit='ns')
        dut.clk.value=1
        await Timer(500,unit='ns')
        return int(dut.uo_out.value)

    await tick()
    dut.rst_n.value=1
    assert await tick()==0
    a=[0,64,64,0,-64,-64]
    b=[0,64,-64]
    cases=[[0]*24,a*4,b*8,[a[n%6]*3//4+b[n%3]//2 for n in range(24)], [40]*24,[-128]*24,[127]*24,[round(60*math.sin(2*math.pi*n/12)) for n in range(24)]]
    rng=random.Random(2026)
    cases += [[rng.randrange(-128,128) for _ in range(24)] for _ in range(64)]
    cases += [[127 if math.cos(2*math.pi*k*n/24)>=0 else -128 for n in range(24)] for k in (4,8)]
    cases += [[127 if math.cos(2*math.pi*k*n/24+phase*math.pi/6)>=0 else -128 for n in range(24)] for k in (4,8) for phase in range(6)]
    for j,samples in enumerate(cases):
        assert await tick(4)==16
        for n,x in enumerate(samples):
            for bit in range(7,-1,-1):
                if rng.randrange(4)==0:
                    assert await tick()==16
                r=await tick(2|((x>>bit)&1))
                assert r==(0 if n==23 and bit==0 else 16), (j,n,bit,r)
        for i in range(83):
            assert await tick()==0
        flags=await tick()
        assert flags&32
        vals=[flags&15]
        for _ in range(15):
            vals.append((await tick(8))&15)
        pa=sum(v<<(4*i) for i,v in enumerate(vals[:7]))
        pb=sum(v<<(4*i) for i,v in enumerate(vals[7:14]))
        peak=vals[14]+16*vals[15]
        assert (pa,pb)==expected(samples),(j,pa,pb,expected(samples))
        assert peak==max(map(abs,samples))
        assert bool(flags&64)==(max(pa,pb)>=16384)
        assert bool(flags&128)==(pb>pa)
        assert not (flags&16)
        assert (await tick(8))&15==vals[0]
        dut._log.info('Frame %d PASS: P_A=%d P_B=%d peak=%d',j,pa,pb,peak)
    # START cancels a partial frame; reset returns to idle.
    assert await tick(4)==16
    await tick(3)
    assert await tick(4)==16
    dut.rst_n.value=0
    assert await tick()==0
    dut.rst_n.value=1
    assert await tick()==0
    assert int(dut.uio_oe.value)==0 and int(dut.uio_out.value)==0
