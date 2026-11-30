[![GDS](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/gds.yaml/badge.svg)](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/gds.yaml) [![Docs](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/docs.yaml/badge.svg)](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/docs.yaml) [![Test](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/test.yaml/badge.svg)](https://github.com/LuisGerardo447/VibraCore-X/actions/workflows/test.yaml)

# VibraCore-X

**A compact dual-channel Goertzel spectral analyzer ASIC designed in Verilog for GlobalFoundries GF180MCU (180 nm) and Tiny Tapeout.**

Developed by the VibraCore Team for the IEEE Open Silicon Bootcamp 2026. The circuit extracts the squared DFT magnitudes of two selected frequency bins from a window of digital samples, using shared arithmetic hardware to minimize silicon area.

[Interactive physical layout](https://luisgerardo447.github.io/VibraCore-X/) | [Project datasheet](docs/info.md) | [Project configuration](info.yaml) | [GitHub Actions](https://github.com/LuisGerardo447/VibraCore-X/actions)

## How it works

VibraCore-X receives 24 signed 8-bit samples in two's complement, serialized most significant bit first. Two Goertzel recurrences evaluate frequency bins k=4 and k=8, corresponding to fs/6 and fs/3, where fs is the external sampling frequency.

For each channel, with coefficient c=+1 or -1:

```text
s[n] = x[n] + c*s[n-1] - s[n-2]
P = s1*s1 + s2*(s2 - c*s1)
```

A shared 13-bit arithmetic unit computes the recurrences, four signed 12-bit shift-and-add products and split-word accumulation. Internal energy registers are 22 bits; the external 28-bit results are zero-extended. The core also reports the absolute peak of the input samples, an alarm flag and the dominant bin.

```text
Serial input -> Goertzel A/B states -> Shared ALU
                                         |
                           Energy A/B, peak, alarm, DOM
                                         |
                              4-bit output multiplexer
```

| Specification | Value |
| --- | --- |
| HDL | Verilog |
| Process | GF180MCU |
| Allocated area | 1 x 1 Tiny Tapeout tile |
| Target clock | 1 MHz |
| Input format | 8-bit signed, MSB first |
| Window length | 24 samples (192 accepted bits) |
| Frequency bins | fs/6 and fs/3 |
| Output | Two 28-bit squared magnitudes and one 8-bit peak |
| Calculation latency | 84 rising clock edges after last accepted bit |
| Alarm threshold | 16384 (unnormalized squared digital counts) |

### Applications

| External sampling rate | Channel A | Channel B | Example |
| --- | ---: | ---: | --- |
| 24 Hz | 4 Hz | 8 Hz | Low-frequency vibration analysis |
| 180 Hz | 30 Hz | 60 Hz | Rotating machinery |
| 360 Hz | 60 Hz | 120 Hz | Electrical instrumentation |
| 6 kHz | 1 kHz | 2 kHz | Audio tone detection and experimental BFSK |

The host controls the sampling rate independently of the ASIC clock. Only the two selected bins are measured; the alarm is not a calibrated physical measurement or damage diagnosis.

## Pinout

| Pin | Name | Function |
| --- | --- | --- |
| ui[0] | DATA | Serial sample bit |
| ui[1] | VALID | Accept DATA on rising clock edge |
| ui[2] | START | Start or restart a window |
| ui[3] | NEXT | Advance result nibble |
| uo[3:0] | Q3:Q0 | Four-bit result bus |
| uo[4] | READY | Ready to receive samples |
| uo[5] | DONE | Results available |
| uo[6] | ALARM | Maximum bin energy >= 16384 |
| uo[7] | DOM | 1 if channel B > A, otherwise 0 |
| clk | CLK | Rising-edge clock |
| rst_n | RESET | Active-low synchronous reset |

Unused dedicated inputs may be tied low. All bidirectional pins remain configured as inputs.

## How to test

1. Supply the clock and hold rst_n low for at least one rising edge, then release reset.
2. Pulse START for one rising edge. READY goes high.
3. Send 24 signed samples, MSB first, holding VALID high for each accepted bit. VALID may be low between bits. Keep START and NEXT low during acquisition.
4. After 192 accepted bits, READY goes low. Wait 84 additional rising edges for DONE to go high.
5. Read the first nibble on Q3:Q0 before pulsing NEXT. Advance one nibble per rising edge with NEXT high. Read 16 nibbles total, least significant first: seven for P_A, seven for P_B, and two for peak. The index wraps after nibble 15.
6. Read ALARM and DOM while DONE is high. Pulse START to acquire the next window.

### Example test vectors

| Input samples (24 total) | P_A | P_B | Peak | ALARM | DOM |
| --- | ---: | ---: | ---: | ---: | ---: |
| All zeros | 0 | 0 | 0 | 0 | 0 |
| [0,64,64,0,-64,-64] repeated 4 times | 786432 | 0 | 64 | 1 | 0 |
| [0,64,-64] repeated 8 times | 0 | 786432 | 64 | 1 | 1 |
| All -128 | 0 | 0 | 128 | 0 | 0 |

### Automated simulation

On a Linux environment with Python, make and Icarus Verilog installed:

```sh
cd test
python -m pip install -r requirements.txt
make
python -m cocotb_tools.check_results results.xml
```

The cocotb suite compares 86 complete windows against an independent direct DFT reference and checks the interface timing, signed extrema, random inputs, pauses and reset/restart behavior. See [test instructions](test/README.md).

For waveform inspection, download the `test-results` artifact from a successful Test workflow, extract `tb.fst` and open it in GTKWave:

```sh
gtkwave tb.fst
```

OSS CAD Suite for Windows: [release specified for the Bootcamp](https://github.com/YosysHQ/oss-cad-suite-build/releases/tag/2026-11-12).

## Physical implementation and verification

The optimized implementation passed the RTL simulation, physical GDS generation, Tiny Tapeout precheck and gate-level simulation. Results for the validated RTL revision [3d44fe7](https://github.com/LuisGerardo447/VibraCore-X/commit/3d44fe75820f1a07bfdae4654edbd863e634354e):

| Metric | Result |
| --- | ---: |
| Synthesized standard-cell area | 28315.88 um² |
| Standard-cell area reduction vs. initial design | 43.83% |
| Global placement utilization | 63.947% |
| RTL windows passed | 86/86 |
| Gate-level windows passed | 86/86 |
| Precheck DRC violations | 0 |

Evidence: [RTL test](https://github.com/LuisGerardo447/VibraCore-X/actions/runs/46182536284), [GDS and physical verification](https://github.com/LuisGerardo447/VibraCore-X/actions/runs/46184471558), [documentation build](https://github.com/LuisGerardo447/VibraCore-X/actions/runs/46182536248). The GDS workflow artifacts contain the layout, reports and gate-level waveforms.

The design has not been submitted for fabrication or tested on physical silicon.

## Repository structure

| File | Purpose |
| --- | --- |
| [src/project.v](src/project.v) | Synthesizable VibraCore-X RTL |
| [src/config.json](src/config.json) | Physical design configuration |
| [info.yaml](info.yaml) | Tiny Tapeout project metadata |
| [docs/info.md](docs/info.md) | Project datasheet and testing protocol |
| [test/tb.v](test/tb.v) | Verilog testbench wrapper |
| [test/test.py](test/test.py) | Automated cocotb verification |

## External hardware

A host MCU or FPGA provides clock, reset, sampled digital data and result readout. An external ADC or digital sensor is required for analog or physical signals. Use compatible logic levels, common ground and appropriate antialiasing.

## Resources and license

- [Tiny Tapeout](https://tinytapeout.com/)
- [GF180 Verilog template](https://github.com/TinyTapeout/ttgf-verilog-template)
- [Tiny Tapeout FAQ](https://tinytapeout.com/faq/)
- [Local hardening guide](https://www.tinytapeout.com/guides/local-hardening/)
- [License](LICENSE)
